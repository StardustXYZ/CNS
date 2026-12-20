import 'package:flutter/material.dart';

import '../theme.dart';
import 'controls.dart';
import 'icons.dart';
import 'vinyl.dart';

class CnsCard extends StatelessWidget {
  const CnsCard({super.key, required this.child, this.border = CnsColors.border, this.padding = 16});
  final Widget child;
  final Color border;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: CnsColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: border),
    ),
    padding: EdgeInsets.all(padding),
    child: child,
  );
}

class PageStatus extends StatelessWidget {
  const PageStatus({super.key, required this.title, this.detail, this.vinyl = const Vinyl(), this.actions = const []});

  final String title;
  final String? detail;
  final Vinyl vinyl;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: vinyl),
            const SizedBox(height: 32),
            Semantics(
              liveRegion: true,
              header: true,
              child: Text(title, style: CnsText.state, textAlign: TextAlign.center),
            ),
            if (detail != null) ...[
              const SizedBox(height: 12),
              Text(detail!, style: CnsText.stateDetail, textAlign: TextAlign.center),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 22),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: actions),
            ],
          ],
        ),
      ),
    ),
  );
}

class RetryCard extends StatelessWidget {
  const RetryCard({super.key, required this.title, required this.detail, required this.onRetry});
  final String title, detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => CnsCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 10,
          children: [
            const CnsIcon(CnsGlyph.warning, color: CnsColors.red, size: 20),
            Expanded(child: Text(title, style: CnsText.cardTitle)),
          ],
        ),
        Text(detail, style: CnsText.subtitle.copyWith(height: 1.5)),
        CnsButton('Riprova', tone: ButtonTone.secondary, glyph: CnsGlyph.retry, onPressed: onRetry),
      ],
    ),
  );
}

class CnsDialog extends StatelessWidget {
  const CnsDialog({
    super.key,
    required this.title,
    required this.content,
    required this.confirm,
    required this.onConfirm,
    this.danger = false,
    this.titleStyle = CnsText.dialog,
    this.glyph,
  });

  final CnsGlyph? glyph;
  final String title, confirm;
  final Widget content;
  final VoidCallback onConfirm;
  final bool danger;
  final TextStyle titleStyle;

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (glyph != null)
              Align(
                alignment: Alignment.centerLeft,
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: glyph == CnsGlyph.remove ? CnsColors.red.withAlpha(0x24) : CnsColors.surface2,
                  child: CnsIcon(glyph!, size: 25, color: glyph == CnsGlyph.remove ? CnsColors.red : CnsColors.text),
                ),
              ),
            Semantics(namesRoute: true, header: true, child: Text(title, style: titleStyle)),
            DefaultTextStyle.merge(style: CnsText.body.copyWith(height: 1.5), child: content),
            ActionPair(
              CnsButton('Annulla', tone: ButtonTone.secondary, onPressed: () => Navigator.pop(context)),
              CnsButton(confirm, tone: danger ? ButtonTone.danger : ButtonTone.primary, onPressed: onConfirm),
              secondWider: confirm.length > 14,
            ),
          ],
        ),
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  bool danger = false,
  TextStyle titleStyle = CnsText.dialog,
  CnsGlyph? glyph,
  String? warning,
}) async =>
    await showDialog<bool>(
      context: context,
      animationStyle: motionStyle(context),
      builder: (dialog) => CnsDialog(
        title: title,
        glyph: glyph,
        content: warning == null
            ? Text(message)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  Text(message),
                  Text(warning, style: CnsText.paragraph.copyWith(color: CnsColors.red)),
                ],
              ),
        confirm: confirm,
        danger: danger,
        titleStyle: titleStyle,
        onConfirm: () => Navigator.pop(dialog, true),
      ),
    ) ??
    false;

AnimationStyle? motionStyle(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? AnimationStyle.noAnimation : null;

Future<T?> showCnsSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  sheetAnimationStyle: motionStyle(context),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: CnsColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: CnsColors.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              builder(context),
            ],
          ),
        ),
      ),
    ),
  ),
);

void say(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      margin: EdgeInsets.fromLTRB(16, 0, 16, Scaffold.maybeOf(context)?.widget.bottomNavigationBar == null ? 28 : 18),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      content: Text(text),
    ),
    snackBarAnimationStyle: motionStyle(context),
  );
}

/// Notifica ricevuta con l'app in primo piano. Il testo arriva da FCM come titolo e corpo.
class ForegroundNotice extends StatelessWidget {
  const ForegroundNotice({super.key, required this.text, required this.onOpen});
  final String text;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [CnsColors.noticeShadow],
              ),
              child: Material(
                color: CnsColors.surface2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: CnsColors.accent),
                ),
                clipBehavior: Clip.antiAlias,
                child: Semantics(
                  button: true,
                  liveRegion: true,
                  child: InkWell(
                    onTap: onOpen,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        spacing: 12,
                        children: [
                          const CnsIcon(CnsGlyph.bell, size: 22, color: CnsColors.accent),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(lines.first, style: CnsText.notice),
                                Text([...lines.skip(1), 'Tocca per aprire Novità.'].join(' '), style: CnsText.caption),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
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
