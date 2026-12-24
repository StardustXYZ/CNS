import 'package:flutter/material.dart';

import '../data/artists.dart';
import '../data/deezer.dart';
import '../data/importer.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/feedback.dart';
import '../widgets/icons.dart';
import '../widgets/navigation.dart';
import '../widgets/vinyl.dart';
import 'list_pages.dart';

/// Import many artists at once: the favourite artists of a public Deezer profile, or a list
/// of names. Before saving, a review: what was found, with the wrong ones to uncheck.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.lista});

  final String lista;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

enum _Source { profile, names }

class _ImportPageState extends State<ImportPage> {
  final _input = TextEditingController();
  _Source _source = _Source.profile;
  late String _destination = widget.lista;
  bool _searching = false;
  bool _saving = false;
  bool _stopped = false;
  (int, int)? _progress;
  String? _problem;
  List<ImportCandidate>? _found;
  List<String> _left = const []; // the names not looked for, when Deezer stopped answering

  @override
  void dispose() {
    _stopped = true; // a search still running stops at the next name
    _input.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final deezer = DeezerScope.of(context);
    final text = _input.text.trim();
    FocusScope.of(context).unfocus();
    if (text.isEmpty) {
      setState(() => _problem = _source == _Source.profile ? 'Incolla il link del profilo.' : 'Scrivi almeno un nome.');
      return;
    }
    final names = _source == _Source.names ? parseNames(text) : const <String>[];
    if (_source == _Source.names && names.length > maxImportNames) {
      setState(() => _problem = 'Al massimo $maxImportNames nomi per volta: ne hai scritti ${names.length}.');
      return;
    }
    setState(() {
      _searching = true;
      _problem = null;
      _found = null;
      _left = const [];
      _progress = null;
    });
    try {
      final found = _source == _Source.profile
          ? await findFromProfile(deezer, text)
          : await findByNames(
              deezer,
              names,
              onProgress: (done, total) {
                if (mounted) setState(() => _progress = (done, total));
              },
              cancelled: () => _stopped,
            );
      if (mounted) setState(() => _found = found);
    } on ImportInterrupted catch (stop) {
      if (mounted) {
        setState(() {
          _found = stop.found;
          _left = stop.left;
        });
      }
    } catch (err) {
      if (mounted) setState(() => _problem = '$err');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _save() async {
    final store = ArtistsScope.of(context);
    final chosen = [
      for (final c in _found ?? const <ImportCandidate>[])
        if (c.selected && c.artist != null) c.artist!,
    ];
    setState(() => _saving = true);
    try {
      final added = await store.addMany(chosen, _destination);
      if (!mounted) return;
      final label = Lists.labels[_destination];
      say(context, switch (added) {
        0 => 'Nessun artista nuovo: erano già tutti nelle tue liste.',
        1 => 'Aggiunto 1 artista a $label.',
        _ => 'Aggiunti $added artisti a $label.',
      });
      if (_left.isEmpty) {
        Navigator.of(context).pop();
      } else {
        // Back to the list with the names still to look for
        setState(() {
          _input.text = _left.join('\n');
          _found = null;
        });
      }
    } catch (err) {
      if (mounted) setState(() => _problem = '$err');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ArtistsScope.of(context);
    final found = _found;
    return Scaffold(appBar: const CnsAppBar('Importa artisti'), body: found == null ? _form() : _review(store, found));
  }

  static const _profileHelp =
      'Il profilo deve essere pubblico: prendo i suoi artisti preferiti. '
      'Nell’app Deezer: Profilo › Condividi › Copia link.';

  Widget _form() {
    final profile = _source == _Source.profile;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          sliver: SliverList.list(
            children: [
              CnsSegments<_Source>(
                labels: const {_Source.profile: 'Profilo Deezer', _Source.names: 'Elenco di nomi'},
                value: _source,
                onChanged: _searching
                    ? null
                    : (s) => setState(() {
                        _source = s;
                        _problem = null;
                        _input.clear();
                      }),
              ),
              const SizedBox(height: 14),
              CnsField(
                label: profile ? 'Link del profilo' : 'Un artista per riga',
                hint: profile ? 'https://www.deezer.com/it/profile/…' : 'Ava Max\nArctic Monkeys\nK/DA',
                controller: _input,
                enabled: !_searching,
                invalid: _problem != null,
                keyboardType: profile ? TextInputType.url : TextInputType.multiline,
                lines: profile ? 1 : 5,
              ),
              const SizedBox(height: 16),
              if (profile) ...[const Text(_profileHelp, style: CnsText.note), const SizedBox(height: 16)],
              if (_problem != null) ...[_ProblemLine(_problem!), const SizedBox(height: 16)],
              CnsButton(
                _searching ? 'Cerco…' : 'Cerca su Deezer',
                glyph: CnsGlyph.search,
                onPressed: _searching ? null : _search,
              ),
              if (!profile) ...[
                const SizedBox(height: 16),
                const Text('Nel passo dopo controlli i risultati e scegli la lista.', style: CnsText.note),
              ],
            ],
          ),
        ),
        if (_searching)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(36, 12, 36, 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 12,
                  children: [
                    const Vinyl(size: 112, spinning: true),
                    const SizedBox(height: 8),
                    const Text('Cerco gli artisti su Deezer', textAlign: TextAlign.center, style: CnsText.state),
                    if (_progress != null) Text('${_progress!.$1} di ${_progress!.$2}', style: CnsText.stateDetail),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _review(ArtistStore store, List<ImportCandidate> found) {
    final usable = [
      for (final c in found)
        if (c.artist != null && store.byId(c.artist!.id) == null) c,
    ];
    final already = found.where((c) => c.artist != null && store.byId(c.artist!.id) != null).length;
    final missing = [
      for (final c in found)
        if (c.artist == null) c.query,
    ];
    final namesakes = <String, List<ImportCandidate>>{};
    for (final c in usable) {
      if (c.titles != null) (namesakes[c.query] ??= []).add(c);
    }
    final others = [
      for (final c in usable)
        if (c.titles == null) c,
    ];
    final selectAll = !others.any((c) => c.selected);
    final chosen = usable.where((c) => c.selected).length;
    final summary = [
      if (already > 0)
        already == 1 ? '1 è già nelle tue liste e lo salto.' : '$already sono già nelle tue liste e li salto.',
      if (missing.isNotEmpty) missing.length == 1 ? '1 non trovato.' : '${missing.length} non trovati.',
    ].join(' ');
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            children: [
              Semantics(
                header: true,
                child: Text(switch (usable.length) {
                  0 => 'Nessun artista nuovo',
                  1 => 'Trovato 1 artista nuovo',
                  final n => 'Trovati $n artisti nuovi',
                }, style: CnsText.state),
              ),
              if (summary.isNotEmpty) ...[const SizedBox(height: 4), Text(summary, style: CnsText.note)],
              if (_left.isNotEmpty) ...[
                const SizedBox(height: 10),
                _ProblemLine(
                  'Deezer ha smesso di rispondere: ${_left.length == 1 ? 'resta 1 nome' : 'restano ${_left.length} nomi'} da cercare. '
                  'Aggiungi questi artisti e poi riprendi da lì.',
                ),
              ],
              const SizedBox(height: 14),
              for (final e in namesakes.entries) ...[
                CnsCard(
                  padding: 14,
                  border: CnsColors.yellow.withAlpha(0x55),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(child: Text(e.key, style: CnsText.cardTitle)),
                          StatusTag(
                            e.value.length == 1 ? '1 omonimo' : '${e.value.length} omonimi',
                            color: CnsColors.yellow,
                          ),
                        ],
                      ),
                      const Text(
                        'Su Deezer ce n’è più di uno. Spunta quelli che vuoi seguire: guarda le canzoni.',
                        style: CnsText.label,
                      ),
                      for (final c in e.value) _candidate(c),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (others.isNotEmpty)
                CnsCard(
                  padding: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(namesakes.isEmpty ? 'Artisti' : 'Gli altri', style: CnsText.cardTitle)),
                          if (others.length > 1)
                            CnsButton(
                              selectAll ? 'Spunta tutti' : 'Togli le spunte',
                              tone: ButtonTone.link,
                              compact: true,
                              onPressed: () => setState(() {
                                for (final c in others) {
                                  c.selected = selectAll;
                                }
                              }),
                            ),
                        ],
                      ),
                      for (final c in others) _candidate(c),
                    ],
                  ),
                ),
              if (missing.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  '${missing.length == 1 ? 'Non trovato' : 'Non trovati'}: ${missing.join(', ')}',
                  style: CnsText.label,
                ),
              ],
              if (_problem != null) ...[const SizedBox(height: 14), _ProblemLine(_problem!)],
            ],
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: CnsColors.bar,
            border: Border(top: BorderSide(color: CnsColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 20),
              child: Column(
                spacing: 9,
                children: [
                  CnsSegments<String>(
                    labels: const {Lists.controllare: 'In Controllare', Lists.recuperando: 'In Recuperando'},
                    value: _destination,
                    onChanged: _saving ? null : (s) => setState(() => _destination = s),
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      CnsButton(
                        'Indietro',
                        tone: ButtonTone.secondary,
                        onPressed: _saving ? null : () => setState(() => _found = null),
                      ),
                      Expanded(
                        child: CnsButton(
                          _saving ? 'Salvo…' : 'Aggiungi $chosen ${chosen == 1 ? 'artista' : 'artisti'}',
                          onPressed: _saving || chosen == 0 ? null : _save,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _candidate(ImportCandidate c) {
    final a = c.artist!;
    final different = !c.exact && c.query.isNotEmpty;
    return CheckRow(
      value: c.selected,
      onChanged: _saving ? null : (v) => setState(() => c.selected = v),
      child: Row(
        spacing: 12,
        children: [
          ArtistPhoto(url: a.picture, name: a.name, size: 44),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name, style: CnsText.choice),
                Text(
                  c.titles != null
                      ? '${fansLabel(a.fans)} · ${a.albums == 1 ? '1 uscita' : '${a.albums} uscite'} · ID ${a.id}'
                      : '${different ? 'Hai scritto «${c.query}» · ' : ''}${fansLabel(a.fans)}',
                  style: different ? CnsText.caption.copyWith(color: CnsColors.yellow) : CnsText.caption,
                ),
                if (c.titles?.isNotEmpty ?? false)
                  Text(c.titles!.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: CnsText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemLine extends StatelessWidget {
  const _ProblemLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      spacing: 8,
      children: [
        const CnsIcon(CnsGlyph.warning, color: CnsColors.red),
        Expanded(child: Text(text, style: CnsText.problem)),
      ],
    ),
  );
}
