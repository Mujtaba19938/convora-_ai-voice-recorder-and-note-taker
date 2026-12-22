import 'dart:async';

import 'package:convora/core/config.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/legal/legal_document.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The Privacy Policy, Terms of Use or account-deletion page, read from the
/// bundled `legal/` HTML so it works offline and matches the web copy.
class LegalScreen extends ConsumerStatefulWidget {
  const new({required this.doc, super.key});

  final LegalDoc doc;

  @override
  ConsumerState<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends ConsumerState<LegalScreen> {
  Future<List<LegalBlock>>? _blocks;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not cached: the bundle's cache would outlive this screen, and the
    // pages are small.
    _blocks ??= DefaultAssetBundle.of(context)
        .loadString(widget.doc.asset, cache: false)
        .then(parseLegalDocument);
  }

  String _title(BuildContext context) {
    final l = context.l10n;
    return switch (widget.doc) {
      LegalDoc.privacy => l.privacyPolicy,
      LegalDoc.terms => l.termsOfUse,
      LegalDoc.deleteAccount => l.deleteAccountHelp,
    };
  }

  Uri get _webUrl => switch (widget.doc) {
    LegalDoc.privacy => AppConfig.privacyUrl,
    LegalDoc.terms => AppConfig.termsUrl,
    LegalDoc.deleteAccount => AppConfig.deleteAccountUrl,
  };

  void _openLink(String href) {
    final page = LegalDoc.fromHref(href);
    if (page != null) {
      unawaited(context.push('/legal/${page.slug}'));
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'mailto')) {
      return;
    }
    unawaited(openLegalPage(context, ref, uri));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.md,
                  Space.lg,
                  Space.md,
                ),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: l.back,
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(_title(context), style: text.headlineSmall),
                      ),
                    ),
                    CircleIconButton(
                      icon: Icons.open_in_new_rounded,
                      tooltip: l.openOnWeb,
                      onPressed: () =>
                          unawaited(openLegalPage(context, ref, _webUrl)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<List<LegalBlock>>(
                  future: _blocks,
                  builder: (context, snapshot) {
                    final blocks = snapshot.data;
                    if (snapshot.hasError) {
                      return Center(child: Text(l.somethingWentWrong));
                    }
                    if (blocks == null) {
                      return const Center(
                        child: CircularProgressIndicator.adaptive(),
                      );
                    }
                    final shown = [
                      for (final b in blocks)
                        // The screen's header already names the page.
                        if (b is! LegalHeading || b.level > 1) b,
                    ];
                    // The documents are in English: keep them left to right
                    // when the app is in Urdu or Arabic.
                    return Directionality(
                      textDirection: TextDirection.ltr,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          0,
                          Space.lg,
                          Space.xxl,
                        ),
                        itemCount: shown.length,
                        itemBuilder: (_, i) =>
                            _Block(block: shown[i], onLink: _openLink),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const new({required this.block, required this.onLink});

  final LegalBlock block;
  final ValueChanged<String> onLink;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium?.copyWith(color: tokens.ink, height: 1.55);
    return switch (block) {
      LegalHeading(:final level, text: final t) => Padding(
        padding: EdgeInsets.only(
          top: level == 2 ? Space.xl : Space.lg,
          bottom: Space.sm,
        ),
        child: Semantics(
          header: true,
          child: Text(t, style: level == 2 ? text.titleLarge : text.titleSmall),
        ),
      ),
      LegalParagraph(:final runs, :final muted) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: _Runs(
          runs: runs,
          style: muted ? body?.copyWith(color: tokens.inkMuted) : body,
          onLink: onLink,
        ),
      ),
      LegalList(:final items, :final numbered) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, item) in items.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: ExcludeSemantics(
                        child: Text(numbered ? '${i + 1}.' : '•', style: body),
                      ),
                    ),
                    Expanded(
                      child: _Runs(runs: item, style: body, onLink: onLink),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      LegalCard(:final children) => Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: GlassSurface(
          tint: tokens.surfaceCard.withValues(alpha: 0.85),
          radius: Radii.md,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.lg,
              Space.lg,
              Space.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in children) _Block(block: c, onLink: onLink),
              ],
            ),
          ),
        ),
      ),
      LegalTable(:final rows) => _Table(rows: rows, style: body),
    };
  }
}

/// A table as one card per row: a phone is too narrow for its columns.
class _Table extends StatelessWidget {
  const new({required this.rows, required this.style});

  final List<List<String>> rows;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final header = rows.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows.skip(1))
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: GlassSurface(
              tint: tokens.surfaceCard.withValues(alpha: 0.85),
              radius: Radii.sm,
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      row.first,
                      style: style?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    for (var i = 1; i < row.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: Text.rich(
                          TextSpan(
                            style: style,
                            children: [
                              if (i < header.length)
                                TextSpan(
                                  text: '${header[i]}: ',
                                  style: TextStyle(color: tokens.inkMuted),
                                ),
                              TextSpan(text: row[i]),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}

/// Styled runs, with tappable links; owns the links' recognizers.
class _Runs extends StatefulWidget {
  const new({required this.runs, required this.style, required this.onLink});

  final List<LegalRun> runs;
  final TextStyle? style;
  final ValueChanged<String> onLink;

  @override
  State<_Runs> createState() => _RunsState();
}

class _RunsState extends State<_Runs> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final tokens = AppTokens.of(context);
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final run in widget.runs)
            TextSpan(
              text: run.text,
              style: TextStyle(
                // Links stand out by colour and weight, not an underline.
                fontWeight: run.bold || run.href != null
                    ? FontWeight.w600
                    : null,
                fontStyle: run.italic ? FontStyle.italic : null,
                color: run.href != null ? tokens.brand : null,
              ),
              recognizer: switch (run.href) {
                final href? =>
                  (TapGestureRecognizer()..onTap = () => widget.onLink(href))
                      .also(_recognizers.add),
                null => null,
              },
            ),
        ],
      ),
    );
  }
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}
