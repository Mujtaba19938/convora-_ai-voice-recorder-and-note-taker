import 'dart:async';

import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_tab.dart';
import 'package:convora/features/ai/voice_message.dart';
import 'package:convora/features/background/background_permission_prompt.dart';
import 'package:convora/features/home/home_screen.dart';
import 'package:convora/features/library/history_tab.dart';
import 'package:convora/features/library/share_import_listener.dart';
import 'package:convora/features/library/widget_recordings.dart';
import 'package:convora/features/reminders/calendar_tab.dart';
import 'package:convora/features/settings/settings_tab.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

enum AppTab {
  record(Icons.radio_button_checked),
  history(Icons.history_rounded),
  calendar(Icons.calendar_month_rounded),
  ai(Icons.auto_awesome),
  settings(Icons.settings_rounded);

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

/// Whether the AI chat has put the tab bar away, to leave room for an answer.
class NavBarHidden extends Notifier<bool> {
  @override
  bool build() => false;

  void hide() => state = true;
  void show() => state = false;
}

final navBarHiddenProvider = NotifierProvider<NavBarHidden, bool>(
  NavBarHidden.new,
);

/// How long the tab bar takes to go or come back.
const navBarMotion = Duration(milliseconds: 420);

/// Height of the floating tab bar.
const double _navBarHeight = 64;

/// Room the floating tab bar takes at the bottom of a tab, above the safe
/// area.
const double navPillClearance = Space.lg + _navBarHeight + Space.sm;

/// Gradient background, tab content and the floating Liquid Glass tab bar.
class AppShell extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final tab = ref.watch(selectedTabProvider);
    final l = context.l10n;
    // Anywhere but the chat it's back.
    void showBar(Object? _, Object? _) =>
        ref.read(navBarHiddenProvider.notifier).show();
    ref
      ..listen(selectedTabProvider, showBar)
      ..listen(aiTabModeProvider, showBar);
    final hidden = tab == AppTab.ai && ref.watch(navBarHiddenProvider);
    final speaking =
        tab == AppTab.ai &&
        ref.watch(voiceMessageProvider.select((v) => v.isActive));
    return PopScope(
      // Back ends a voice message, then brings the bar back, and only then
      // leaves the app.
      canPop: !hidden && !speaking,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (speaking) {
          unawaited(ref.read(voiceMessageProvider.notifier).cancel());
        } else {
          ref.read(navBarHiddenProvider.notifier).show();
        }
      },
      child: BackgroundPermissionPrompt(
        child: ShareImportListener(
          child: WidgetRecordingsListener(
            // GlassScaffold brings no Material, which the tabs' fields and
            // rows draw on.
            child: Material(
              type: MaterialType.transparency,
              child: GlassScaffold(
                // It leaves the fade out by itself only for a bare GlassTabBar.
                bottomEdgeFade: false,
                // Tabs keep their full height and see the keyboard inset
                // themselves: the chat input rides on the keyboard, which
                // simply covers the tab bar.
                resizeToAvoidBottomInset: false,
                background: GradientBackground(
                  colors: tokens.homeGradient,
                  child: const SizedBox.expand(),
                ),
                // Its icons default to iOS blue; ours follow the app's theme.
                body: IconTheme(
                  data: Theme.of(context).iconTheme,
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
                bottomBar: _HideableBar(
                  hidden: hidden,
                  child: GlassTabBar.bottom(
                    selectedIndex: tab.index,
                    onTabSelected: (i) => ref
                        .read(selectedTabProvider.notifier)
                        .select(AppTab.values[i]),
                    selectedIconColor: tokens.brand,
                    unselectedIconColor: tokens.ink,
                    selectedLabelColor: tokens.brand,
                    unselectedLabelColor: tokens.ink,
                    settings: tintedGlass(
                      context,
                      tokens.surfaceCard.withValues(alpha: 0.6),
                    ).copyWith(blur: 14),
                    // Near-white in light mode, so the open tab stands out.
                    indicatorColor: tokens.surfaceCard.withValues(alpha: 0.75),
                    textStyle: Theme.of(context).textTheme.labelSmall,
                    tabs: [
                      for (final t in AppTab.values)
                        GlassTab(
                          icon: Icon(t.icon),
                          label: t.label(l),
                          semanticsIdentifier: 'tab-${t.name}',
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides the tab bar down and fades it out, or back in.
class _HideableBar extends StatelessWidget {
  const new({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : navBarMotion;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: AnimatedSlide(
          offset: Offset(0, hidden ? 0.6 : 0),
          duration: duration,
          curve: Curves.easeInOutCubic,
          child: AnimatedOpacity(
            opacity: hidden ? 0 : 1,
            duration: duration,
            curve: Curves.easeInOut,
            child: child,
          ),
        ),
      ),
    );
  }
}
