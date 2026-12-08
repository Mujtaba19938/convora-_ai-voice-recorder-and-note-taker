import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recording_controller.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class HistoryTab extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final items = ref.watch(recordingsProvider);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: Space.xl),
            Semantics(
              header: true,
              child: Text('History', style: text.headlineMedium),
            ),
            const SizedBox(height: Space.lg),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'No recordings yet.\nTap the mic on Record to start.',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 120),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.sm),
                      itemBuilder: (context, i) {
                        final r = items[i];
                        return Dismissible(
                          key: ValueKey(r.id),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => ref
                              .read(recordingsProvider.notifier)
                              .remove(r.id),
                          child: ListTile(
                            tileColor: Colors.white.withValues(alpha: 0.8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                            leading: CircleAvatar(
                              backgroundColor: tokens.brand,
                              foregroundColor: Colors.white,
                              child: const Icon(Icons.graphic_eq_rounded),
                            ),
                            title: Text(r.name),
                            subtitle: Text(formatLong(r.duration)),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: tokens.inkMuted,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
