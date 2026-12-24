import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convora/core/config.dart';
import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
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
    this.notes = '',
  });

  /// e.g. "1.4.2".
  final String version;

  /// CI's run number, which only goes up.
  final int build;
  final Uri apkUrl;

  /// In bytes.
  final int apkSize;

  /// The start of the release's description: what's new.
  final String notes;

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
      notes: releaseNotes(json['body']),
    );
  }
  return null;
}

/// The first paragraph of a release's description, at most [lines] lines:
/// the "what's new" list at the top of the release notes
/// (WHATS_NEW.md), for the update screen.
String releaseNotes(Object? body, {int lines = 6}) {
  if (body is! String) return '';
  final paragraph = <String>[];
  for (final line in body.split('\n').map((l) => l.trim())) {
    if (line.isEmpty) {
      if (paragraph.isNotEmpty) break;
      continue;
    }
    paragraph.add(line);
  }
  return paragraph.take(lines).join('\n');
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
  const new(this.release, {this.failed = false, this.needsPermission = false});

  final AppRelease release;

  /// The last download failed.
  final bool failed;

  /// Android needs "Install unknown apps" turned on for Convora first.
  final bool needsPermission;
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
  /// How long a check on returning to the app waits after the last one,
  /// so switching apps for a moment doesn't ask GitHub again.
  static const quietInterval = Duration(minutes: 15);

  @override
  UpdateState build() => const UpdateIdle();

  /// Asks GitHub for the latest build; returns it if it is newer.
  Future<AppRelease?> check() async {
    if (!ref.read(selfUpdateProvider)) return null;
    if (state is UpdateDownloading) return null;
    // A build already found stays required while GitHub is asked again.
    final known = switch (state) {
      UpdateAvailable(:final release) => release,
      _ => null,
    };
    state = const UpdateChecking();
    final AppRelease? latest;
    try {
      latest = await ref.read(updateSourceProvider).latest();
    } on Object catch (e) {
      debugPrint('Checking for updates failed: $e');
      if (ref.mounted) {
        state = known == null
            ? const UpdateCheckFailed()
            : UpdateAvailable(known);
      }
      return known;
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

  /// Checks when the app opens, and when it comes back to the front
  /// ([resumed]) unless the last check was within [quietInterval].
  Future<AppRelease?> checkOnOpen({bool resumed = false}) async {
    if (!ref.read(selfUpdateProvider)) return null;
    if (state case UpdateAvailable(:final release)) return release;
    if (resumed) {
      final last = ref.read(settingsProvider).lastUpdateCheck;
      final now = ref.read(clockProvider)();
      if (last != null && now.difference(last) < quietInterval) return null;
    }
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
    if (!await installer.canInstall()) {
      if (ref.mounted) state = UpdateAvailable(release, needsPermission: true);
      return InstallOutcome.needsPermission;
    }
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
      if (ref.mounted) state = UpdateAvailable(release, failed: true);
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

/// Installs the available update, asking for "Install unknown apps" first
/// if Android needs it.
Future<void> startUpdate(BuildContext context, WidgetRef ref) async {
  final outcome = await ref.read(updateControllerProvider.notifier).install();
  if (!context.mounted) return;
  final l = context.l10n;
  switch (outcome) {
    case InstallOutcome.needsPermission:
      final open = await showAppDialog<bool>(
        context,
        title: l.updateAllowTitle,
        message: l.updateAllowBody,
        choices: [
          DialogChoice(l.cancel, false),
          DialogChoice(l.openSettings, true, primary: true),
        ],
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

/// The build the app must be updated to before it can be used, once one
/// newer than this one has been found; null otherwise.
final requiredUpdateProvider = Provider<AppRelease?>((ref) {
  if (!ref.watch(selfUpdateProvider)) return null;
  return switch (ref.watch(updateControllerProvider)) {
    UpdateAvailable(:final release) => release,
    UpdateDownloading(:final release) => release,
    _ => null,
  };
});

/// Whether a recording is under way (running or paused); the gate never
/// interrupts one.
final updateGateBusyProvider = Provider<bool>(
  (ref) => switch (ref.watch(backgroundKeeperProvider)) {
    BackgroundJob.recording || BackgroundJob.paused => true,
    BackgroundJob.none ||
    BackgroundJob.processing ||
    BackgroundJob.downloading => false,
  },
);

/// Checks GitHub for a newer build when the app opens and whenever it comes
/// back to the front (at most every [UpdateController.quietInterval]), and
/// covers the whole app with an update screen until it's installed.
///
/// Never checks or covers the app during a recording; it checks once the
/// recording ends. Offline, the app opens as usual. Does nothing outside
/// the sideloaded APK.
class UpdateGate extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> {
  AppLifecycleListener? _lifecycle;

  /// A check skipped because a recording was under way.
  bool _owed = false;

  @override
  void initState() {
    super.initState();
    if (!ref.read(selfUpdateProvider)) return;
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_check(resumed: true)),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _check({bool resumed = false}) async {
    if (!mounted) return;
    if (ref.read(updateGateBusyProvider)) {
      _owed = true;
      return;
    }
    await ref
        .read(updateControllerProvider.notifier)
        .checkOnOpen(resumed: resumed);
  }

  @override
  Widget build(BuildContext context) {
    if (_lifecycle != null) {
      ref.listen(updateGateBusyProvider, (_, busy) {
        if (!busy && _owed) {
          _owed = false;
          unawaited(_check());
        }
      });
    }
    final release = ref.watch(requiredUpdateProvider);
    final busy = ref.watch(updateGateBusyProvider);
    if (release == null || busy) return widget.child;
    return Stack(
      children: [
        // Nothing behind the update screen can be reached.
        ExcludeSemantics(child: AbsorbPointer(child: widget.child)),
        Positioned.fill(child: _UpdateRequiredScreen(release: release)),
      ],
    );
  }
}

class _UpdateRequiredScreen extends ConsumerWidget {
  const new({required this.release});

  final AppRelease release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final state = ref.watch(updateControllerProvider);
    final downloading = state is UpdateDownloading;
    final progress = state is UpdateDownloading ? state.progress : null;
    final failed = state is UpdateAvailable && state.failed;
    final needsPermission = state is UpdateAvailable && state.needsPermission;
    final controller = ref.read(updateControllerProvider.notifier);
    return Material(
      color: Colors.transparent,
      child: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xl),
              child: GlassSurface(
                padding: const EdgeInsets.all(Space.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.system_update_rounded,
                      size: 44,
                      color: tokens.brand,
                    ),
                    const SizedBox(height: Space.md),
                    Semantics(
                      header: true,
                      child: Text(
                        l.updateRequiredTitle,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      l.updateRequiredBody(
                        release.version,
                        _megabytes(release.apkSize),
                      ),
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
                    ),
                    if (release.notes.isNotEmpty) ...[
                      const SizedBox(height: Space.lg),
                      Text(l.whatsNew, style: text.titleMedium),
                      const SizedBox(height: Space.xs),
                      Text(
                        release.notes,
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                    ],
                    const SizedBox(height: Space.xl),
                    if (failed || needsPermission) ...[
                      Text(
                        failed ? l.updateFailedRetry : l.updateAllowBody,
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(
                          color: failed ? tokens.recordDot : tokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: Space.md),
                    ],
                    if (downloading) ...[
                      LinearProgressIndicator(value: progress),
                      const SizedBox(height: Space.sm),
                      Text(
                        l.updateDownloading(((progress ?? 0) * 100).round()),
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                    ] else if (needsPermission)
                      FilledButton(
                        onPressed: () => unawaited(
                          ref.read(apkInstallerProvider).openInstallSettings(),
                        ),
                        child: Text(l.openSettings),
                      ),
                    if (!downloading) ...[
                      if (needsPermission) const SizedBox(height: Space.sm),
                      FilledButton(
                        onPressed: () => unawaited(controller.install()),
                        child: Text(l.updateNow),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
