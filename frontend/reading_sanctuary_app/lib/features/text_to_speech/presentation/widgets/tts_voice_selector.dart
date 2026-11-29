import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/widgets/clay_components.dart';

class TtsVoiceSelectorSheet extends StatefulWidget {
  final List<Map<String, String>> voices;
  final Map<String, String>? selectedVoice;
  final Future<void> Function(Map<String, String>) onVoiceSelected;

  const TtsVoiceSelectorSheet({
    super.key,
    required this.voices,
    required this.selectedVoice,
    required this.onVoiceSelected,
  });

  static void show(
    BuildContext context, {
    required List<Map<String, String>> voices,
    required Map<String, String>? selectedVoice,
    required Future<void> Function(Map<String, String>) onVoiceSelected,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.3,
        maxChildSize: 0.88,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: TtsVoiceSelectorSheet(
            voices: voices,
            selectedVoice: selectedVoice,
            onVoiceSelected: onVoiceSelected,
          ),
        ),
      ),
    );
  }

  @override
  State<TtsVoiceSelectorSheet> createState() => _TtsVoiceSelectorSheetState();
}

class _TtsVoiceSelectorSheetState extends State<TtsVoiceSelectorSheet> {
  String _query = '';
  bool _applying = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final preferredLanguage =
        Localizations.localeOf(context).languageCode.toLowerCase();
    int rank(Map<String, String> voice) =>
        (voice['locale'] ?? '').toLowerCase().split(RegExp(r'[-_]')).first ==
                preferredLanguage
            ? 0
            : 1;
    final voices = widget.voices.where((voice) {
      final metadata = [
        voice['name'],
        voice['locale'],
        voice['quality'],
        if (voice['network_required'] == '0') 'offline',
        if (voice['network_required'] == '1') 'network',
      ].whereType<String>().join(' ').toLowerCase();
      return _query.split(RegExp(r'\s+')).every(metadata.contains);
    }).toList();
    voices.sort((a, b) {
      final order = rank(a).compareTo(rank(b));
      if (order != 0) return order;
      final locale = (a['locale'] ?? '').compareTo(b['locale'] ?? '');
      return locale != 0
          ? locale
          : (a['name'] ?? '').compareTo(b['name'] ?? '');
    });
    final languageCount = voices
        .map((voice) =>
            (voice['locale'] ?? '').split(RegExp(r'[-_]')).first.toLowerCase())
        .where((language) => language.isNotEmpty)
        .toSet()
        .length;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${voices.length} voices / $languageCount languages',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ClayColors.textDark,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: ClayColors.deepPurple),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search voice, locale (en-US), or quality',
              ),
            ),
          ),
          if (_applying) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const Divider(color: Color(0xFFEDE5F8), height: 1),
          if (voices.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  _query.isEmpty
                      ? 'No device voices found'
                      : 'No matching voices',
                  style: GoogleFonts.inter(
                    color: ClayColors.textMuted,
                    fontSize: 14,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: voices.length,
                separatorBuilder: (ctx, i) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final voice = voices[index];
                  final name = voice['name'] ?? 'Voice ${index + 1}';
                  final locale = voice['locale'] ?? '';
                  final isSelected =
                      widget.selectedVoice?['name'] == voice['name'] &&
                          widget.selectedVoice?['locale'] == locale;

                  return Material(
                    color: isSelected
                        ? const Color(0xFFFAF7FE)
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: isSelected
                          ? const BorderSide(color: Color(0xFFDDD2F5))
                          : BorderSide.none,
                    ),
                    child: ListTile(
                      leading: Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.record_voice_over_outlined,
                        color: isSelected
                            ? ClayColors.deepPurple
                            : ClayColors.textMuted.withValues(alpha: 0.6),
                      ),
                      title: Text(
                        name,
                        style: GoogleFonts.inter(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? ClayColors.deepPurple
                              : ClayColors.textDark,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: locale.isNotEmpty
                          ? Text(
                              locale,
                              style: GoogleFonts.inter(
                                  fontSize: 12, color: ClayColors.textMuted),
                            )
                          : null,
                      onTap: _applying
                          ? null
                          : () async {
                              setState(() {
                                _applying = true;
                                _error = null;
                              });
                              try {
                                await widget.onVoiceSelected(voice);
                                if (context.mounted)
                                  Navigator.of(context).pop();
                              } catch (_) {
                                if (mounted)
                                  setState(() {
                                    _applying = false;
                                    _error =
                                        'This voice could not be activated. Try another installed voice.';
                                  });
                              }
                            },
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
