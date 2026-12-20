import 'package:flutter/material.dart';

import '../data/discografia.dart' show kinds;
import '../theme.dart';
import 'icons.dart';

enum ButtonTone { primary, secondary, link, paper, danger, remove }

class CnsButton extends StatelessWidget {
  const CnsButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.glyph,
    this.tone = ButtonTone.primary,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final CnsGlyph? glyph;
  final ButtonTone tone;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    final child = glyph == null
        ? text
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CnsIcon(glyph!),
              const SizedBox(width: 8),
              Flexible(child: text),
            ],
          );
    final style = ButtonStyle(
      minimumSize: compact ? const WidgetStatePropertyAll(Size(48, 44)) : null,
      textStyle: compact ? const WidgetStatePropertyAll(CnsText.smallButton) : null,
      padding: compact ? const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14, vertical: 8)) : null,
    );
    return switch (tone) {
      ButtonTone.link => TextButton(style: style, onPressed: onPressed, child: child),
      ButtonTone.secondary => OutlinedButton(style: style, onPressed: onPressed, child: child),
      ButtonTone.remove => OutlinedButton(
        style: style.merge(
          OutlinedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: CnsColors.red,
            side: const BorderSide(color: CnsColors.redBorder),
          ),
        ),
        onPressed: onPressed,
        child: child,
      ),
      ButtonTone.primary => FilledButton(style: style, onPressed: onPressed, child: child),
      ButtonTone.paper || ButtonTone.danger => FilledButton(
        style: style.merge(
          FilledButton.styleFrom(
            backgroundColor: tone == ButtonTone.paper ? CnsColors.text : CnsColors.danger,
            foregroundColor: tone == ButtonTone.paper ? CnsColors.ink : Colors.white,
          ),
        ),
        onPressed: onPressed,
        child: child,
      ),
    };
  }
}

/// I pulsanti restano affiancati finché c'è spazio per entrambe le etichette.
class ActionPair extends StatelessWidget {
  const ActionPair(this.first, this.second, {super.key, this.secondWider = false});
  final Widget first, second;
  final bool secondWider; // per un'etichetta lunga

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 266 * MediaQuery.textScalerOf(context).scale(1)) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [first, second]);
      }
      return Row(
        spacing: 8,
        children: [
          Expanded(flex: secondWider ? 3 : 1, child: first),
          Expanded(flex: secondWider ? 5 : 1, child: second),
        ],
      );
    },
  );
}

class CnsSegments<T> extends StatelessWidget {
  const CnsSegments({super.key, required this.labels, required this.value, required this.onChanged});
  final Map<T, String> labels;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        top: 3,
        bottom: 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: CnsColors.background,
            border: Border.all(color: CnsColors.border),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in labels.entries)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: e.key == value,
                    inMutuallyExclusiveGroup: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: onChanged == null ? null : () => onChanged!(e.key),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 34),
                        margin: const EdgeInsets.symmetric(vertical: 7),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          color: e.key == value ? CnsColors.surface2 : Colors.transparent,
                        ),
                        child: Text(
                          e.value,
                          textAlign: TextAlign.center,
                          style: CnsText.pill.copyWith(color: e.key == value ? CnsColors.text : CnsColors.textMuted),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class CnsField extends StatelessWidget {
  const CnsField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.invalid = false,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.action,
    this.onSubmitted,
    this.onChanged,
    this.autofillHints,
    this.autofocus = false,
    this.enabled = true,
    this.lines = 1,
  });

  final String label;
  final TextEditingController controller;
  final String? hint, helper;
  final bool invalid, obscure, autofocus, enabled;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted, onChanged;
  final Iterable<String>? autofillHints;
  final int lines; // più di una: il campo cresce col testo fino al doppio

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      ExcludeSemantics(child: Text(label, style: CnsText.label)),
      Semantics(
        label: label,
        child: TextField(
          controller: controller,
          obscureText: obscure,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines * 2,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: keyboardType,
          textInputAction: action,
          autofillHints: autofillHints,
          enabled: enabled,
          autofocus: autofocus,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          style: CnsText.field,
          decoration: InputDecoration(
            constraints: const BoxConstraints(minHeight: 52),
            hintText: hint,
            suffixIcon: suffix,
            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 15),
            enabledBorder: invalid ? fieldBorder(CnsColors.red) : null,
            focusedBorder: invalid ? fieldBorder(CnsColors.red) : null,
          ),
        ),
      ),
      if (helper != null) Text(helper!, style: CnsText.small),
    ],
  );
}

class KindPill extends StatelessWidget {
  const KindPill(this.kind, {super.key, this.label, required this.selected, required this.onSelected});
  final String? label;
  final String kind;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final color = label == null ? CnsColors.kinds[kind]! : CnsColors.text;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: () => onSelected(!selected),
        borderRadius: BorderRadius.circular(24),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? color : CnsColors.border, width: 1.5),
            color: selected ? color.withAlpha(0x26) : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (selected) CnsIcon(CnsGlyph.check, color: color, size: 14, stroke: 3),
              Text(
                label ?? kinds[kind]!.label,
                style: CnsText.pill.copyWith(color: selected ? color : CnsColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReleaseTag extends StatelessWidget {
  const ReleaseTag(this.kind, {super.key, this.compact = false});
  final String kind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = CnsColors.kinds[kind] ?? CnsColors.textMuted;
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 20 : 24),
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9),
      decoration: BoxDecoration(color: color.withAlpha(0x1F), borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Container(
            width: compact ? 5 : 6,
            height: compact ? 5 : 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          Flexible(
            child: Text(
              kinds[kind]?.label ?? 'Uscita',
              style: (compact ? CnsText.compactTag : CnsText.tag).copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.label, {super.key, this.color = CnsColors.accent});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 22),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withAlpha(0x1F), borderRadius: BorderRadius.circular(11)),
    child: Text(label, style: CnsText.badge.copyWith(color: color)),
  );
}

class CnsSwitch extends StatelessWidget {
  const CnsSwitch(this.label, {super.key, this.detail, required this.value, required this.onChanged});
  final String label;
  final String? detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(label, style: CnsText.option),
                  if (detail != null) Text(detail!, style: CnsText.caption),
                ],
              ),
            ),
            SizedBox(
              width: 46, // the Material switch is 52 wide
              child: FittedBox(
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  padding: EdgeInsets.zero,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  thumbColor: const WidgetStatePropertyAll(Colors.white),
                  activeTrackColor: CnsColors.green,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A single expandable section with a full-width touch target.
class Disclosure extends StatefulWidget {
  const Disclosure(
    this.label, {
    super.key,
    required this.child,
    this.detail,
    this.style = CnsText.pill,
    this.color = CnsColors.textMuted,
  });
  final String label;
  final TextStyle style;
  final Color color;
  final Widget child;
  final String? detail; // a line under the label, shown when open

  @override
  State<Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<Disclosure> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        button: true,
        expanded: expanded,
        child: InkWell(
          onTap: () => setState(() => expanded = !expanded),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    CnsIcon(expanded ? CnsGlyph.down : CnsGlyph.next, color: widget.color, size: 16),
                    Expanded(
                      child: Text(widget.label, style: widget.style.copyWith(color: widget.color)),
                    ),
                  ],
                ),
                if (expanded && widget.detail != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 22),
                    child: Text(widget.detail!, style: CnsText.label),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (expanded) widget.child,
    ],
  );
}

/// Il titoletto maiuscolo di una sezione, con un comando a destra se serve.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = CnsColors.faint, this.action});
  final String text;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          label: text,
          child: ExcludeSemantics(
            child: Text(text.toUpperCase(), style: CnsText.eyebrow.copyWith(color: color)),
          ),
        ),
      ),
      ?action,
    ],
  );
}

/// Una riga che si spunta: il riquadro sta a destra, come nelle tavole.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.value, required this.onChanged, required this.child});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      checked: value,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            spacing: 12,
            children: [
              Expanded(child: child),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: value ? CnsColors.green : null,
                  borderRadius: BorderRadius.circular(7),
                  border: value ? null : Border.all(width: 2, color: CnsColors.faint),
                ),
                child: value ? const Center(child: CnsIcon(CnsGlyph.check, size: 16, color: Colors.white)) : null,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
