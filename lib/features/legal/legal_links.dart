import 'dart:async';

import 'package:convora/core/config.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a web page outside the app (the phone's browser).
abstract interface class LinkOpener {
  /// Whether the page could be opened.
  Future<bool> open(Uri url);
}

class BrowserLinkOpener implements LinkOpener {
  @override
  Future<bool> open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Exception {
      return false;
    }
  }
}

/// Records the pages a test asked to open.
class FakeLinkOpener implements LinkOpener {
  final opened = <Uri>[];
  bool works = true;

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return works;
  }
}

final linkOpenerProvider = Provider<LinkOpener>((ref) => BrowserLinkOpener());

/// Opens [url], with a snackbar when no browser could open it.
Future<void> openLegalPage(BuildContext context, WidgetRef ref, Uri url) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l10n.linkFailed;
  final ok = await ref.read(linkOpenerProvider).open(url);
  if (!ok) {
    messenger?.showSnackBar(SnackBar(content: Text(failed)));
  }
}

/// "By continuing you agree to the Terms of Use and Privacy Policy.", with
/// both names as links to the published pages.
class LegalNotice extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<LegalNotice> createState() => _LegalNoticeState();
}

class _LegalNoticeState extends ConsumerState<LegalNotice> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => unawaited(openLegalPage(context, ref, AppConfig.termsUrl));
  late final _privacy = TapGestureRecognizer()
    ..onTap = () =>
        unawaited(openLegalPage(context, ref, AppConfig.privacyUrl));

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final base = text.bodySmall?.copyWith(color: tokens.inkMuted);
    final link = base?.copyWith(
      color: tokens.ink,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );
    // The sentence is translated whole; the two names are cut back in.
    const termsMark = '\u{E000}';
    const privacyMark = '\u{E001}';
    final sentence = l.termsAgree(termsMark, privacyMark);
    final spans = <InlineSpan>[];
    var rest = sentence;
    while (rest.isNotEmpty) {
      final t = rest.indexOf(termsMark);
      final p = rest.indexOf(privacyMark);
      final next = t < 0 ? (p < 0 ? null : p) : (p < 0 || t < p ? t : p);
      if (next == null) {
        spans.add(TextSpan(text: rest));
        break;
      }
      if (next > 0) spans.add(TextSpan(text: rest.substring(0, next)));
      final isTerms = next == t;
      spans.add(
        TextSpan(
          text: isTerms ? l.termsOfUse : l.privacyPolicy,
          style: link,
          recognizer: isTerms ? _terms : _privacy,
        ),
      );
      rest = rest.substring(next + 1);
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      textAlign: TextAlign.center,
    );
  }
}
