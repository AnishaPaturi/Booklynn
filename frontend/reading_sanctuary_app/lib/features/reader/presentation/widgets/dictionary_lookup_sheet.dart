import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/widgets/clay_components.dart';
import '../../data/services/dictionary_service.dart';

class DictionaryLookupSheet extends StatefulWidget {
  final String selectedText;
  final String? bookTitle;
  final DictionaryService dictionaryService;

  const DictionaryLookupSheet({
    super.key,
    required this.selectedText,
    this.bookTitle,
    required this.dictionaryService,
  });

  static Future<void> show(
    BuildContext context, {
    required String selectedText,
    String? bookTitle,
    DictionaryService? dictionaryService,
  }) {
    final service = dictionaryService ?? DictionaryService();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DictionaryLookupSheet(
        selectedText: selectedText,
        bookTitle: bookTitle,
        dictionaryService: service,
      ),
    );
  }

  @override
  State<DictionaryLookupSheet> createState() => _DictionaryLookupSheetState();
}

class _DictionaryLookupSheetState extends State<DictionaryLookupSheet> {
  late final String _word;
  WordDefinitionResult? _definition;
  bool _loading = true;
  bool _saved = false;
  List<VocabularyEntry> _vocabulary = const [];

  @override
  void initState() {
    super.initState();
    _word = widget.dictionaryService.normalizeWord(widget.selectedText);
    _loadData();
  }

  Future<void> _loadData() async {
    final defFuture = widget.dictionaryService.fetchDefinition(_word);
    final vocabFuture = widget.dictionaryService.getSavedVocabulary();
    final results = await Future.wait([defFuture, vocabFuture]);
    if (!mounted) return;
    final def = results[0] as WordDefinitionResult?;
    final vocab = results[1] as List<VocabularyEntry>;
    setState(() {
      _definition = def;
      _vocabulary = vocab;
      _saved = vocab.any((v) => v.word.toLowerCase() == _word.toLowerCase());
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFAF6EE),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _word.isNotEmpty ? _word : widget.selectedText.trim(),
                          style: GoogleFonts.nunito(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: ClayColors.textDark,
                          ),
                        ),
                        if (_definition?.phonetic != null ||
                            _definition?.partOfSpeech != null)
                          Text(
                            [
                              if (_definition?.partOfSpeech != null)
                                _definition!.partOfSpeech!,
                              if (_definition?.phonetic != null)
                                _definition!.phonetic!,
                            ].join(' · '),
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              color: ClayColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: ClayColors.deepPurple),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: ClayColors.deepPurple,
                    ),
                  ),
                )
              else if (_definition != null) ...[
                for (var i = 0; i < _definition!.definitions.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${i + 1}. ${_definition!.definitions[i]}',
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        height: 1.4,
                        color: ClayColors.textDark,
                      ),
                    ),
                  ),
                ],
                if (_definition!.example != null &&
                    _definition!.example!.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 4, bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F0FA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '"${_definition!.example!}"',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                        color: ClayColors.textMuted,
                      ),
                    ),
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'No built-in definition found offline. You can open this text in an installed dictionary or translation app below, or save it to your vocabulary list.',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: ClayColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),

              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () async {
                      final q = widget.selectedText.trim();
                      final uri = Uri.https('www.google.com', '/search', {
                        'q': q.contains(' ') ? q : 'define $q',
                      });
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(Icons.travel_explore_rounded, size: 17),
                    label: const Text('Search Google'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ClayColors.deepPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final res = await widget.dictionaryService
                          .lookupInInstalledApp(widget.selectedText);
                      if (!res.launched && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'No external dictionary app detected on this device.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 17),
                    label: const Text('Dictionary App'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ClayColors.primaryPurple,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final res = await widget.dictionaryService
                          .translateInInstalledApp(widget.selectedText);
                      if (!res.launched && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'No compatible translation app detected on this device.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.translate_rounded, size: 17),
                    label: const Text('Translate'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ClayColors.deepPurple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _word.isEmpty
                        ? null
                        : () async {
                            if (_saved) {
                              await widget.dictionaryService.removeWord(_word);
                            } else {
                              await widget.dictionaryService.saveWord(
                                word: _word,
                                definition:
                                    _definition?.definitions.firstOrNull,
                                bookTitle: widget.bookTitle,
                              );
                            }
                            final updated = await widget.dictionaryService
                                .getSavedVocabulary();
                            if (mounted) {
                              setState(() {
                                _vocabulary = updated;
                                _saved = !_saved;
                              });
                            }
                          },
                    icon: Icon(
                      _saved
                          ? Icons.bookmark_added_rounded
                          : Icons.bookmark_add_outlined,
                      size: 17,
                    ),
                    label: Text(_saved ? 'Saved Word' : 'Save Word'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ClayColors.deepPurple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),

              if (_vocabulary.isNotEmpty) ...[
                const Divider(height: 24),
                Text(
                  'Collected Vocabulary (${_vocabulary.length})',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: ClayColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _vocabulary
                      .take(12)
                      .map(
                        (v) => Chip(
                          label: Text(
                            v.word,
                            style: GoogleFonts.inter(fontSize: 12),
                          ),
                          backgroundColor: const Color(0xFFEDE5F8),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
