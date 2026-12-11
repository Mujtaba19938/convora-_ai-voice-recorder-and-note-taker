import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _sara = AppUser(id: 'uid-1', email: 'sara@example.com', name: 'Sara');

Recording _recording(String id, {String? filePath, String? transcript}) =>
    Recording(
      id: id,
      name: 'Recording $id',
      duration: const Duration(minutes: 2),
      createdAt: DateTime(2026, 12, 1, 10).add(Duration(hours: id.length)),
      filePath: filePath,
      transcript: transcript,
    );

void main() {
  late InMemoryRecordingsStore store;
  late FakeCloudSync cloud;
  late FakeAuthService auth;
  late ProviderContainer container;
  late FakeBillingService billing;

  void start({
    AppUser? user = _sara,
    List<Recording> local = const [],
    Plan plan = Plan.ultra,
  }) {
    billing = FakeBillingService()
      ..plan = PlanInfo(plan: plan, limits: PlanLimits.of(plan));
    store = InMemoryRecordingsStore(local);
    cloud = FakeCloudSync();
    auth = FakeAuthService(user: user);
    container = ProviderContainer(
      overrides: [
        recordingsStoreProvider.overrideWithValue(store),
        cloudSyncProvider.overrideWithValue(cloud),
        authServiceProvider.overrideWithValue(auth),
        billingServiceProvider.overrideWithValue(billing),
      ],
    );
    addTearDown(container.dispose);
  }

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  List<String> ids() => [
    for (final r in container.read(recordingsProvider)) r.id,
  ];

  Future<void> settle() async {
    container
      ..read(authProvider)
      ..read(recordingsProvider);
    // The plan is known before the first backup, as in the app.
    await container.read(planProvider.future);
    await pumpEventQueue();
    await repo().flush();
  }

  test('a new recording is backed up with its audio', () async {
    start();
    await settle();
    final id = repo().add(
      name: 'Standup',
      duration: const Duration(minutes: 1),
      filePath: '/a.m4a',
    );
    await pumpEventQueue();
    await repo().flush();

    expect(cloud.records[id]!.data['name'], 'Standup');
    expect(cloud.records[id]!.data.containsKey('filePath'), isFalse);
    expect(cloud.uploadedAudio, ['/a.m4a']);
    expect(repo().byId(id)!.audioInCloud, isTrue);
    expect(store.sync.dirty, isEmpty);
    expect(container.read(syncStatusProvider), SyncStatus.synced);

    // A later change sends the text again, not the audio.
    repo().update(id, (r) => r.copyWith(transcript: 'Hello'));
    await pumpEventQueue();
    await repo().flush();
    expect(cloud.records[id]!.data['transcript'], 'Hello');
    expect(cloud.uploadedAudio, ['/a.m4a']);
  });

  test('after a reinstall, signing in brings the recordings back', () async {
    start(user: null);
    cloud.records['7'] = CloudRecording(
      id: '7',
      data: _recording('7', transcript: 'Plan').toCloudJson(),
      hasAudio: true,
    );
    await settle();
    expect(ids(), isEmpty);

    await auth.signInWithGoogle();
    await pumpEventQueue();
    await repo().flush();

    final back = repo().byId('7')!;
    expect(back.transcript, 'Plan');
    expect(back.filePath, isNull);
    expect(back.hasAudio, isTrue);
    expect(store.saved.map((r) => r.id), ['7']);

    // Playing it downloads the audio first.
    final path = await repo().ensureAudio('7');
    expect(path, '/restored/7.m4a');
    expect(cloud.downloads, ['/restored/7.m4a']);
    expect(repo().byId('7')!.filePath, '/restored/7.m4a');
  });

  test('recordings made before any sign-in join the account', () async {
    start(local: [_recording('1', filePath: '/1.m4a')]);
    await settle();
    expect(cloud.records.keys, ['1']);
    expect(cloud.uploadedAudio, ['/1.m4a']);
    expect(store.sync.owner, 'uid-1');
  });

  test('deleting removes it from the backup too', () async {
    start(local: [_recording('1'), _recording('22')]);
    await settle();
    expect(cloud.records.keys, unorderedEquals(['1', '22']));

    repo().remove('1');
    await pumpEventQueue();
    await repo().flush();
    expect(cloud.records.keys, ['22']);

    repo().removeAll();
    await pumpEventQueue();
    await repo().flush();
    expect(cloud.records, isEmpty);
    expect(store.sync.deleted, isEmpty);
  });

  test('offline changes wait and go up on the next sync', () async {
    start();
    await settle();
    cloud.offline = true;
    final id = repo().add(name: 'Offline', duration: Duration.zero);
    await pumpEventQueue();
    await repo().flush();
    expect(cloud.records, isEmpty);
    expect(store.sync.dirty, {id});
    expect(container.read(syncStatusProvider), SyncStatus.failed);

    cloud.offline = false;
    await repo().syncNow(pull: true);
    expect(cloud.records.keys, [id]);
    expect(container.read(syncStatusProvider), SyncStatus.synced);
  });

  test('another account signing in never sees these recordings', () async {
    start(local: [_recording('1', filePath: '/1.m4a')]);
    await settle();
    expect(store.sync.owner, 'uid-1');

    await auth.signOut();
    // The server keeps each account's backup apart; Omar's is empty.
    cloud.records.clear();
    auth.accounts['omar@example.com'] = 'secret12';
    await auth.signIn(email: 'omar@example.com', password: 'secret12');
    await pumpEventQueue();
    await repo().flush();

    expect(ids(), isEmpty);
    expect(store.deletedAudio, ['/1.m4a']);
    expect(store.sync.owner, 'uid-omar@example.com');
    // Sara's recording didn't go into Omar's backup.
    expect(cloud.records, isEmpty);
  });

  test('deleting the account deletes its backup', () async {
    start(local: [_recording('1')]);
    await settle();
    await repo().forgetAccount('token-uid-1');
    expect(ids(), isEmpty);
    expect(cloud.purges, ['token-uid-1']);
    expect(cloud.records, isEmpty);
    expect(store.sync.owner, isNull);
  });

  test('Free backs nothing up but still restores', () async {
    start(plan: Plan.free);
    cloud.records['7'] = CloudRecording(
      id: '7',
      data: _recording('7').toCloudJson(),
      hasAudio: false,
    );
    await settle();
    await repo().syncNow(pull: true);
    final id = repo().add(
      name: 'Standup',
      duration: const Duration(minutes: 1),
      filePath: '/a.m4a',
    );
    await pumpEventQueue();
    await repo().flush();

    expect(ids(), containsAll(['7', id]));
    expect(cloud.records.keys, ['7']);
    expect(container.read(syncStatusProvider), SyncStatus.notInPlan);
  });

  test('Pro backs up the text but not the audio', () async {
    start(plan: Plan.pro);
    await settle();
    final id = repo().add(
      name: 'Standup',
      duration: const Duration(minutes: 1),
      filePath: '/a.m4a',
    );
    await pumpEventQueue();
    await repo().flush();

    expect(cloud.records[id]!.data['name'], 'Standup');
    expect(cloud.uploadedAudio, isEmpty);
    expect(repo().byId(id)!.audioInCloud, isFalse);
    expect(container.read(syncStatusProvider), SyncStatus.synced);
  });
}
