import 'package:flutter/material.dart';

import '../theme.dart';
import 'icons.dart';
import 'vinyl.dart';

class CnsPage {
  const CnsPage(this.label, this.icon, this.description);
  final String label, description;
  final CnsGlyph icon;
}

const cnsPages = [
  CnsPage('Controllare', CnsGlyph.bell, 'Ti avviso quando esce qualcosa di nuovo.'),
  CnsPage('Recuperando', CnsGlyph.records, 'Le discografie che stai ascoltando, dall’inizio.'),
  CnsPage('Novità', CnsGlyph.news, 'Le uscite nuove degli artisti in Controllare.'),
  CnsPage('Impostazioni', CnsGlyph.settings, 'Account, notifiche e copia di sicurezza.'),
];

const novitaIndex = 2;

class CnsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CnsAppBar(this.title, {super.key});
  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(61);

  @override
  Widget build(BuildContext context) => AppBar(
    titleSpacing: 4,
    leadingWidth: 58,
    leading: Padding(
      padding: const EdgeInsets.only(left: 10),
      child: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const CnsIcon(CnsGlyph.back, size: 24),
        onPressed: () => Navigator.maybePop(context),
      ),
    ),
    title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
  );
}

class HeaderAction extends StatelessWidget {
  const HeaderAction(this.glyph, this.tooltip, this.onPressed, {super.key, this.primary = false});
  final String tooltip;
  final CnsGlyph glyph;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: tooltip,
    padding: const EdgeInsets.all(2),
    icon: Container(
      alignment: Alignment.center,
      height: 44,
      width: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primary ? CnsColors.green : CnsColors.surface2,
        border: primary ? null : Border.all(color: CnsColors.border),
      ),
      child: CnsIcon(glyph, color: primary ? Colors.white : CnsColors.text, size: 22),
    ),
  );
}

class PageHeader extends StatelessWidget {
  const PageHeader(this.index, {super.key, this.actions = const []});
  final int index;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final page = cnsPages[index];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const Vinyl.logo(size: 26),
                const SizedBox(width: 8),
                const Text('CNS', style: CnsText.brand),
                const SizedBox(width: 8),
                const Expanded(child: Text('Chi Ni Sindimu', style: CnsText.small)),
                if (actions.isNotEmpty) Row(spacing: 4, children: actions),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(page.label, style: CnsText.page),
            ),
          ),
          const SizedBox(height: 4),
          Text(page.description, style: CnsText.subtitle),
        ],
      ),
    );
  }
}

class CnsMenu extends StatelessWidget {
  const CnsMenu({super.key, required this.selectedIndex, required this.counts, required this.onSelected});
  final int selectedIndex;
  final List<int> counts;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Material(
    color: CnsColors.bar,
    child: SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: CnsColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
        child: LayoutBuilder(
          builder: (context, box) {
            final split = MediaQuery.textScalerOf(context).scale(12) * 6.45 > box.maxWidth / 4;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final (i, page) in cnsPages.indexed) Expanded(child: _destination(page, i, split))],
            );
          },
        ),
      ),
    ),
  );

  Widget _destination(CnsPage page, int i, bool split) {
    final selected = i == selectedIndex;
    final color = selected ? CnsColors.accent : CnsColors.textMuted;
    final count = counts[i];
    return Semantics(
      button: true,
      selected: selected,
      label: count == 0 ? page.label : '${page.label}, $count',
      excludeSemantics: true,
      onTap: () => onSelected(i),
      child: InkWell(
        onTap: () => onSelected(i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: 30,
                    width: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: selected ? CnsColors.accent.withValues(alpha: .16) : Colors.transparent,
                    ),
                    child: CnsIcon(page.icon, size: 22, color: color),
                  ),
                  if (count > 0)
                    Positioned(
                      top: -4,
                      left: count < 10 ? 36 : null,
                      right: count < 10 ? null : -6,
                      child: Container(
                        alignment: Alignment.center,
                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: i == novitaIndex ? CnsColors.green : CnsColors.surface2,
                        ),
                        child: Text(
                          '$count',
                          style: CnsText.count.copyWith(color: i == novitaIndex ? Colors.white : CnsColors.textMuted),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                split ? const ['Control-\nlare', 'Recupe-\nrando', 'Novità', 'Impo-\nstazioni'][i] : page.label,
                textAlign: TextAlign.center,
                style: CnsText.menu.copyWith(fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La testata e gli avvisi scorrono con la pagina. Gli stati occupano lo spazio rimasto.
class TabBody extends StatelessWidget {
  const TabBody({
    super.key,
    required this.index,
    required this.banner,
    this.actions = const [],
    this.children = const [],
    this.status,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 24),
  });
  final EdgeInsets padding;
  final int index;
  final Widget banner;
  final List<Widget> actions, children;
  final Widget? status;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: PageHeader(index, actions: actions)),
      SliverToBoxAdapter(child: banner),
      if (children.isNotEmpty)
        SliverPadding(
          padding: padding,
          sliver: SliverList.list(children: children),
        ),
      if (status != null) StatusSliver(child: status!),
    ],
  );
}

/// Il testo viene misurato alla larghezza effettiva del riquadro, anche sui tablet.
class StatusSliver extends StatelessWidget {
  const StatusSliver({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) => SliverToBoxAdapter(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (constraints.viewportMainAxisExtent - constraints.precedingScrollExtent).clamp(0, double.infinity),
        ),
        child: child,
      ),
    ),
  );
}
