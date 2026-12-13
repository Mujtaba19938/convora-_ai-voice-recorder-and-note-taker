import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_tab.dart';
import 'package:convora/features/background/background_permission_prompt.dart';
import 'package:convora/features/home/home_screen.dart';
import 'package:convora/features/library/history_tab.dart';
import 'package:convora/features/library/share_import_listener.dart';
import 'package:convora/features/library/widget_recordings.dart';
import 'package:convora/features/reminders/calendar_tab.dart';
import 'package:convora/features/settings/settings_tab.dart';
import 'package:convora/features/updates/updates.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

enum AppTab {
  record(Icons.radio_button_checked),
  history(Icons.history_rounded),
  calendar(Icons.calendar_month_rounded),
  ai(Icons.auto_awesome),
  settings(Icons.settings_outlined);

  new(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    record => l.tabRecord,
    history => l.tabHistory,
    calendar => l.tabCalendar,
    ai => l.tabAi,
    settings => l.tabSettings,
  };
}

/// The tab the shell shows; other screens can switch it.
class SelectedTab extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.record;

  // A method reads better as a tear-off for the nav pill.
  // ignore: use_setters_to_change_properties
  void select(AppTab tab) => state = tab;
}

final selectedTabProvider = NotifierProvider<SelectedTab, AppTab>(
  SelectedTab.new,
);

/// Room the floating nav pill takes at the bottom of a tab, above the
/// safe area.
const double navPillClearance = Space.lg + 60 + Space.sm;

/// Gradient background, tab content and the floating nav pill.
class AppShell extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final tab = ref.watch(selectedTabProvider);
    return BackgroundPermissionPrompt(
      child: ShareImportListener(
        child: UpdateCheckListener(
          child: WidgetRecordingsListener(
            child: Scaffold(
              extendBody: true,
              // Tabs keep their full height and see the keyboard inset
              // themselves: the chat input rides on the keyboard, which
              // simply covers the pill.
              resizeToAvoidBottomInset: false,
              body: GradientBackground(
                colors: tokens.homeGradient,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _ScrollEdge(
                        child: IndexedStack(
                          index: tab.index,
                          children: const [
                            HomeTab(),
                            HistoryTab(),
                            CalendarTab(),
                            AiTab(),
                            SettingsTab(),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: MediaQuery.paddingOf(context).bottom + Space.lg,
                      child: Center(
                        child: _NavPill(
                          selected: tab,
                          onSelected: ref
                              .read(selectedTabProvider.notifier)
                              .select,
                        ),
                      ),
                    ),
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

/// On iPhone, fades tab content where it slides under the floating tab
/// pill, as Apple's scroll edge effect does, so it softens into the glass
/// instead of colliding with it. Unchanged on Android.
class _ScrollEdge extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isApple(context)) return child;
    final band = MediaQuery.paddingOf(context).bottom + navPillClearance;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final start = bounds.height <= band
            ? 0.0
            : (bounds.height - band) / bounds.height;
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.white, Colors.white, Color(0x59FFFFFF)],
          stops: [0, start, 1],
        ).createShader(bounds);
      },
      child: child,
    );
  }
}

class _NavPill extends StatelessWidget {
  const new({required this.selected, required this.onSelected});

  final AppTab selected;
  final ValueChanged<AppTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return GlassSurface(
      role: GlassRole.controls,
      radius: Radii.pill,
      padding: const EdgeInsets.all(Space.xs + 2),
      tint: AppTokens.of(context).surfaceCard.withValues(alpha: 0.75),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tab in AppTab.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _NavItem(
                tab: tab,
                selected: tab == selected,
                // The AI tab carries the brand accent even when idle.
                accent: tab == AppTab.ai ? tokens.brand : null,
                onTap: () => onSelected(tab),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const new({
    required this.tab,
    required this.selected,
    required this.onTap,
    this.accent,
  });

  final AppTab tab;
  final bool selected;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final label = tab.label(context.l10n);
    final bg = selected ? tokens.inkButton : accent ?? tokens.surfaceCard;
    final fg = selected
        ? tokens.onInkButton
        : accent != null
        ? Colors.white
        : tokens.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: GlassPressable(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                // Ring marks the selected tab in addition to the fill colour.
                border: selected
                    ? Border.all(color: tokens.surfaceCard, width: 2)
                    : null,
              ),
              child: Icon(tab.icon, color: fg, size: 20),
            ),
          ),
        ),
      ),
    );
  }
}
