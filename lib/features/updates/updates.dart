import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// A published Convora build, from a GitHub release.
@immutable
class AppRelease {
  const new({
    required this.version,
    required this.build,
    required this.apkUrl,
    required this.apkSize,
  });

  /// e.g. "1.4.2".
  final String version;

  /// CI's run number, which only goes up.
  final int build;
  final Uri apkUrl;

  /// In bytes.
  final int apkSize;

  @override
  bool operator ==(Object other) =>
      other is AppRelease && other.build == build && other.apkUrl == apkUrl;

  @override
  int get hashCode => Object.hash(build, apkUrl);
}

final _tag = RegExp(r'^v(\d+(?:\.\d+)*)-build\.(\d+)$');

/// Reads GitHub's "latest release" JSON; null if it isn't a Convora build
/// with an APK, e.g. a tag named differently.
AppRelease? parseRelease(Object? json) {
  if (json is! Map<String, Object?>) return null;
  final tag = json['tag_name'];
  if (tag is! String) return null;
  final match = _tag.firstMatch(tag);
  if (match == null) return null;
  final assets = json['assets'];
  if (assets is! List<Object?>) return null;
  for (final asset in assets) {
    if (asset is! Map<String, Object?> || asset['name'] != 'convora.apk') {
      continue;
    }
    final url = asset['browser_download_url'];
    final size = asset['size'];
    final uri = url is String ? Uri.tryParse(url) : null;
    if (uri == null || uri.scheme != 'https' || size is! int) return null;
    return AppRelease(
      version: match.group(1)!,
      build: int.parse(match.group(2)!),
      apkUrl: uri,
      apkSize: size,
    );
  }
  return null;
}

/// Where releases come from.
abstract interface class UpdateSource {
  /// The newest published build; throws when it can't be reached.
  Future<AppRelease?> latest();

  /// Downloads [release]'s APK and returns the file's path. [onProgress]
  /// gets 0..1.
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  });
}

class GitHubUpdateSource implements UpdateSource {
  new({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<AppRelease?> latest() async {
    final response = await _client
        .get(
          AppConfig.latestReleaseUrl,
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 404) return null; // no release yet
    if (response.statusCode != 200) {
      throw HttpException('GitHub answered ${response.statusCode}');
    }
    return parseRelease(jsonDecode(response.body));
  }

  @override
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  }) async {
    // The cache's updates/ folder, which Updates.kt's FileProvider shares
    // with Android's installer.
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    await dir.create(recursive: true);
    final file = File('${dir.path}/update.apk');
    final response = await _client.send(http.Request('GET', release.apkUrl));
    if (response.statusCode != 200) {
      throw HttpException('Download answered ${response.statusCode}');
    }
    final total = response.contentLength ?? release.apkSize;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0, 1));
      }
    } finally {
      await sink.close();
    }
    if (received != release.apkSize) {
      await file.delete();
      throw const HttpException('The download was incomplete');
    }
    return file.path;
  }
}

/// Hands a downloaded APK to Android's installer.
abstract interface class ApkInstaller {
  /// Whether "Install unknown apps" is allowed for Convora.
  Future<bool> canInstall();

  /// Opens that setting for Convora.
  Future<void> openInstallSettings();

  /// Opens Android's "Do you want to update this app?" screen.
  Future<void> install(String path);
}

class ChannelApkInstaller implements ApkInstaller {
  static const _channel = MethodChannel('com.convora.convora/updates');

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});
}

class FakeUpdateSource implements UpdateSource {
  AppRelease? release;
  Exception? error;
  Exception? downloadError;
  int checks = 0;
  final downloads = <AppRelease>[];

  @override
  Future<AppRelease?> latest() async {
    checks++;
    if (error case final e?) throw e;
    return release;
  }

  @override
  Future<String> download(
    AppRelease release, {
    required void Function(double) onProgress,
  }) async {
    if (downloadError case final e?) throw e;
    downloads.add(release);
    onProgress(0.5);
    onProgress(1);
    return '/cache/updates/update.apk';
  }
}

class FakeApkInstaller implements ApkInstaller {
  bool allowed = true;
  final calls = <String>[];

  @override
  Future<bool> canInstall() async => allowed;

  @override
  Future<void> openInstallSettings() async => calls.add('settings');

  @override
  Future<void> install(String path) async => calls.add('install $path');
}

/// Where the updater is in its work.
sealed class UpdateState {
  const new();
}

class UpdateIdle extends UpdateState {
  const new();
}

class UpdateChecking extends UpdateState {
  const new();
}

class UpdateUpToDate extends UpdateState {
  const new();
}

class UpdateCheckFailed extends UpdateState {
  const new();
}

class UpdateAvailable extends UpdateState {
  const new(this.release);

  final AppRelease release;
}

class UpdateDownloading extends UpdateState {
  const new(this.release, this.progress);

  final AppRelease release;

  /// 0..1.
  final double progress;
}

/// What [UpdateController.install] did.
enum InstallOutcome {
  /// Android's installer is open.
  started,

  /// "Install unknown apps" is off for Convora; nothing was downloaded.
  needsPermission,

  /// The download failed.
  failed,

  /// There was nothing to install.
  nothing,
}

/// Whether this build updates itself: the sideloaded Android APK only.
final selfUpdateProvider = Provider<bool>(
  (ref) =>
      AppConfig.selfUpdate &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android,
);

/// This build's number, compared with the releases'.
final currentBuildProvider = Provider<int>((ref) => AppConfig.buildNumber);

final updateSourceProvider = Provider<UpdateSource>(
  (ref) => GitHubUpdateSource(),
);

final apkInstallerProvider = Provider<ApkInstaller>(
  (ref) => ChannelApkInstaller(),
);

/// Looks for a newer build on GitHub and installs it.
class UpdateController extends Notifier<UpdateState> {
  /// How long a quiet check on launch waits after the last one.
  static const quietInterval = Duration(hours: 24);

  @override
  UpdateState build() => const UpdateIdle();

  /// Asks GitHub for the latest build; returns it if it is newer.
  Future<AppRelease?> check() async {
    if (!ref.read(selfUpdateProvider)) return null;
    if (state is UpdateDownloading) return null;
    state = const UpdateChecking();
    final AppRelease? latest;
    try {
      latest = await ref.read(updateSourceProvider).latest();
    } on Object catch (e) {
      debugPrint('Checking for updates failed: $e');
      if (ref.mounted) state = const UpdateCheckFailed();
      return null;
    }
    if (!ref.mounted) return null;
    ref
        .read(settingsProvider.notifier)
        .setLastUpdateCheck(ref.read(clockProvider)());
    if (latest != null && latest.build > ref.read(currentBuildProvider)) {
      state = UpdateAvailable(latest);
      return latest;
    }
    state = const UpdateUpToDate();
    return null;
  }

  /// [check], unless the last check was within [quietInterval].
  Future<AppRelease?> checkQuietly() async {
    if (!ref.read(selfUpdateProvider)) return null;
    final last = ref.read(settingsProvider).lastUpdateCheck;
    final now = ref.read(clockProvider)();
    if (last != null && now.difference(last) < quietInterval) return null;
    return await check();
  }

  /// Downloads the available build and opens Android's installer.
  Future<InstallOutcome> install() async {
    final release = switch (state) {
      UpdateAvailable(:final release) => release,
      _ => null,
    };
    if (release == null) return InstallOutcome.nothing;
    final installer = ref.read(apkInstallerProvider);
    if (!await installer.canInstall()) return InstallOutcome.needsPermission;
    if (!ref.mounted) return InstallOutcome.nothing;
    state = UpdateDownloading(release, 0);
    try {
      final path = await ref
          .read(updateSourceProvider)
          .download(
            release,
            onProgress: (p) {
              if (ref.mounted) state = UpdateDownloading(release, p);
            },
          );
      await installer.install(path);
    } on Object catch (e) {
      debugPrint('Installing the update failed: $e');
      if (ref.mounted) state = UpdateAvailable(release);
      return InstallOutcome.failed;
    }
    // Back to offering it, in case the user cancels Android's screen.
    if (ref.mounted) state = UpdateAvailable(release);
    return InstallOutcome.started;
  }
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

/// A size like "72.3 MB".
String _megabytes(int bytes) =>
    '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

/// Offers [release]; on Update, downloads and installs it.
Future<void> showUpdateDialog(
  BuildContext context,
  WidgetRef ref,
  AppRelease release,
) async {
  final l = context.l10n;
  final update = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.updateAvailableTitle),
      content: Text(
        l.updateAvailableBody(
          release.version,
          release.build,
          _megabytes(release.apkSize),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.updateLater),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.updateNow),
        ),
      ],
    ),
  );
  if ((update ?? false) && context.mounted) await startUpdate(context, ref);
}

/// Installs the available update, asking for "Install unknown apps" first
/// if Android needs it.
Future<void> startUpdate(BuildContext context, WidgetRef ref) async {
  final outcome = await ref.read(updateControllerProvider.notifier).install();
  if (!context.mounted) return;
  final l = context.l10n;
  switch (outcome) {
    case InstallOutcome.needsPermission:
      final open = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.updateAllowTitle),
          content: Text(l.updateAllowBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.openSettings),
            ),
          ],
        ),
      );
      if (open ?? false) {
        await ref.read(apkInstallerProvider).openInstallSettings();
      }
    case InstallOutcome.failed:
      unawaited(Toaster.of(context).show(l.updateDownloadFailed));
    case InstallOutcome.started:
    case InstallOutcome.nothing:
      break;
  }
}

/// Looks for an update when the app opens, at most once a day, and offers
/// it. Does nothing outside the sideloaded APK.
class UpdateCheckListener extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UpdateCheckListener> createState() =>
      _UpdateCheckListenerState();
}

class _UpdateCheckListenerState extends ConsumerState<UpdateCheckListener> {
  @override
  void initState() {
    super.initState();
    if (!ref.read(selfUpdateProvider)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  Future<void> _check() async {
    final release = await ref
        .read(updateControllerProvider.notifier)
        .checkQuietly();
    if (release != null && mounted) {
      await showUpdateDialog(context, ref, release);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
