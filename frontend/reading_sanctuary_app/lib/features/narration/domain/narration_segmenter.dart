import 'narration_models.dart';

class SegmenterResult {
  final String documentType;
  final String narrativePerspective;
  final String? povCharacter;
  final List<NarrationSegment> segments;
  final List<NarrationCastMember> characters;

  const SegmenterResult({
    required this.documentType,
    required this.narrativePerspective,
    this.povCharacter,
    required this.segments,
    required this.characters,
  });
}

class TextChunk {
  final int offset;
  final String text;
  const TextChunk(this.offset, this.text);
}

/// Deterministic document structure and dialogue segmenter.
///
/// It runs fully offline for the low-cost Multi-Voice mode and acts as the
/// validation fallback when AI analysis is unavailable or fails validation.
class NarrationSegmenter {
  static const Set<String> _stopNames = {
    'The', 'A', 'An', 'I', 'He', 'She', 'It', 'They', 'We', 'You', 'But', 'And',
    'Then', 'When', 'While', 'After', 'Before', 'Chapter', 'Narrator', 'Teacher',
    'Student', 'Question', 'Answer', 'Why', 'What', 'Who', 'Where', 'Yes', 'No',
    'This', 'That', 'There', 'Here', 'His', 'Her', 'Their', 'Our', 'My', 'As',
    'At', 'In', 'On', 'For', 'To', 'Of', 'With', 'From', 'If', 'So', 'Now',
    'Not', 'All', 'One', 'Some', 'Many', 'Each', 'Every', 'Because', 'Although',
    'However', 'Therefore', 'Notice', 'Example', 'Summary', 'Note',
  };

  static const Map<String, String> _knownGenders = {
    'tara': 'FEMALE', 'emma': 'FEMALE', 'olivia': 'FEMALE', 'sophia': 'FEMALE',
    'ava': 'FEMALE', 'mia': 'FEMALE', 'isabella': 'FEMALE', 'amelia': 'FEMALE',
    'harper': 'FEMALE', 'evelyn': 'FEMALE', 'abigail': 'FEMALE', 'emily': 'FEMALE',
    'elizabeth': 'FEMALE', 'ella': 'FEMALE', 'scarlett': 'FEMALE', 'grace': 'FEMALE',
    'chloe': 'FEMALE', 'victoria': 'FEMALE', 'riley': 'FEMALE', 'aria': 'FEMALE',
    'lily': 'FEMALE', 'zoe': 'FEMALE', 'hannah': 'FEMALE', 'layla': 'FEMALE',
    'nora': 'FEMALE', 'maya': 'FEMALE', 'priya': 'FEMALE', 'ananya': 'FEMALE',
    'sara': 'FEMALE', 'sarah': 'FEMALE', 'mary': 'FEMALE', 'jane': 'FEMALE',
    'rose': 'FEMALE', 'alice': 'FEMALE', 'clara': 'FEMALE', 'luna': 'FEMALE',
    'anna': 'FEMALE', 'elena': 'FEMALE', 'nina': 'FEMALE', 'kate': 'FEMALE',
    'catherine': 'FEMALE', 'margaret': 'FEMALE', 'lucy': 'FEMALE', 'susan': 'FEMALE',
    'diana': 'FEMALE', 'john': 'MALE', 'james': 'MALE', 'michael': 'MALE',
    'robert': 'MALE', 'david': 'MALE', 'william': 'MALE', 'richard': 'MALE',
    'joseph': 'MALE', 'thomas': 'MALE', 'charles': 'MALE', 'christopher': 'MALE',
    'daniel': 'MALE', 'matthew': 'MALE', 'anthony': 'MALE', 'mark': 'MALE',
    'donald': 'MALE', 'steven': 'MALE', 'paul': 'MALE', 'andrew': 'MALE',
    'joshua': 'MALE', 'kenneth': 'MALE', 'kevin': 'MALE', 'brian': 'MALE',
    'george': 'MALE', 'edward': 'MALE', 'ronald': 'MALE', 'timothy': 'MALE',
    'jason': 'MALE', 'jeffrey': 'MALE', 'ryan': 'MALE', 'jacob': 'MALE',
    'gary': 'MALE', 'nicholas': 'MALE', 'eric': 'MALE', 'jonathan': 'MALE',
    'stephen': 'MALE', 'larry': 'MALE', 'justin': 'MALE', 'scott': 'MALE',
    'brandon': 'MALE', 'benjamin': 'MALE', 'samuel': 'MALE', 'raymond': 'MALE',
    'gregory': 'MALE', 'frank': 'MALE', 'alexander': 'MALE', 'patrick': 'MALE',
    'jack': 'MALE', 'dennis': 'MALE', 'jerry': 'MALE', 'tyler': 'MALE',
    'aaron': 'MALE', 'henry': 'MALE', 'arthur': 'MALE', 'liam': 'MALE',
    'noah': 'MALE', 'ethan': 'MALE', 'lucas': 'MALE', 'mason': 'MALE',
    'logan': 'MALE', 'oliver': 'MALE', 'elijah': 'MALE', 'alex': 'MALE',
    'leo': 'MALE', 'max': 'MALE', 'adam': 'MALE',
  };

  static final RegExp _labeledLine =
      RegExp(r"^\s*([A-Z][A-Za-z0-9 .'\-]{0,29}):\s+(.+)$", dotAll: true);
  static final RegExp _povHeading = RegExp(
      r"^\s*chapter\s+[0-9ivxlcdm]+\s*[—–:\-]\s*([A-Z][A-Za-z .'\-]{1,30})\s*$",
      caseSensitive: false);
  static final RegExp _anyHeading = RegExp(
      r'^\s*(chapter|part|section|unit|lesson|prologue|epilogue)\b[^\n]{0,60}$',
      caseSensitive: false);
  static const String _verbList =
      'said|replied|asked|whispered|shouted|answered|murmured|cried|exclaimed|added|continued|muttered|yelled|snapped|laughed|breathed|called|responded|thought|wondered|realized|remembered|imagined|mused|sighed';
  static final RegExp _nameBeforeVerb = RegExp(
      "\\b([A-Z][a-z]{1,20}(?:\\s+[A-Z][a-z]{1,20})?)\\s*,?\\s*(?:$_verbList)\\b");
  static final RegExp _nameAfterVerb = RegExp(
      '(?:$_verbList)\\s+([A-Z][a-z]{1,20})\\b',
      caseSensitive: false);
  static final RegExp _pronounVerb = RegExp(
      r'\b(he|she)\b\s*,?\s*(?:said|replied|asked|whispered|shouted|answered|murmured|cried|exclaimed|added|continued|thought)\b',
      caseSensitive: false);
  static final RegExp _internalVerb = RegExp(
      r'\b(thought|wondered|realized|remembered|imagined|mused)\b',
      caseSensitive: false);
  static final RegExp _scientific = RegExp(
      r'\b(H2O|CO2|NaCl|H2SO4|HCl|NH3|CH4|NaOH|CaCO3|ΔH|ΔG|[A-Z][a-z]?[₀-₉]+|[⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]|\d+\s*°\s*[CF])\b');
  static final RegExp _research = RegExp(
      r'^\s*(abstract|introduction|methodology|methods|results|discussion|conclusion|references)\s*$',
      caseSensitive: false,
      multiLine: true);

  static String slug(String value) {
    final s = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return s.isEmpty ? 'narrator' : s;
  }

  static String detectDocumentType(String text, String? hint) {
    if (hint != null && hint.trim().isNotEmpty && hint.toUpperCase() != 'UNKNOWN') {
      return hint.trim().toUpperCase();
    }
    if (text.trim().isEmpty) return 'UNKNOWN';
    final sample = text.length > 24000 ? text.substring(0, 24000) : text;
    var labeled = 0;
    final labeledSpeakers = <String>{};
    for (final line in sample.split(RegExp(r'\r?\n'))) {
      final m = _labeledLine.firstMatch(line.trim());
      if (m != null) {
        labeled++;
        labeledSpeakers.add(slug(m.group(1)!));
        if (labeled >= 2 && labeledSpeakers.length >= 2) break;
      }
    }
    if (labeled >= 2 && labeledSpeakers.length >= 2) return 'CONVERSATION';
    final sci = _count(_scientific, sample);
    final lower = sample.toLowerCase();
    final academicKeyword = lower.contains('chemistry') ||
        lower.contains('chemical') ||
        lower.contains('equation') ||
        lower.contains('atom') ||
        lower.contains('molecule') ||
        lower.contains('notes') ||
        lower.contains('theorem');
    if (sci >= 2 || (sci >= 1 && academicKeyword)) {
      return (lower.contains('chem') || lower.contains('atom') || lower.contains('bond'))
          ? 'ACADEMIC_CHEMISTRY'
          : 'ACADEMIC';
    }
    if (_research.hasMatch(sample)) return 'RESEARCH';
    if (_anyHeading.hasMatch(sample) || sample.contains('"') || sample.contains('“')) {
      return 'FICTION';
    }
    return 'NON_FICTION';
  }

  static int _count(RegExp pattern, String text) {
    var count = 0;
    for (final _ in pattern.allMatches(text)) {
      count++;
      if (count >= 20) break;
    }
    return count;
  }

  static SegmenterResult segment({
    required String documentId,
    required int chapterIndex,
    required String chapterId,
    int? pageNumber,
    String? epubAnchor,
    required String sourceText,
    String? documentType,
    List<NarrationCastMember> cast = const [],
    String? chapterTitle,
  }) {
    final text = sourceText;
    final docId = documentId.trim().isEmpty ? 'doc' : documentId;
    final docType = detectDocumentType(text, documentType);
    if (text.trim().isEmpty) {
      return SegmenterResult(
        documentType: docType,
        narrativePerspective: 'THIRD_PERSON',
        segments: const [],
        characters: const [],
      );
    }
    final registry = <String, NarrationCastMember>{};
    final castGenders = <String, String>{};
    for (final member in cast) {
      castGenders[slug(member.displayName)] = member.gender;
      castGenders[member.speakerId] = member.gender;
      _register(registry, member.speakerId,
          member.displayName.isEmpty ? 'Narrator' : member.displayName,
          member.roleType, member.gender, member.aliases);
    }

    final lines = _splitLines(text);
    var labeledCount = 0;
    final labeledSpeakers = <String>{};
    for (final line in lines) {
      final m = _labeledLine.firstMatch(line.trimmed);
      if (m != null && line.trimmed.length <= 600) {
        labeledCount++;
        labeledSpeakers.add(slug(m.group(1)!));
      }
    }
    final conversation = labeledCount >= 2 && labeledSpeakers.length >= 2;

    String? povCharacter;
    String? headingTitle;
    var firstContentLine = -1;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trimmed.isEmpty) continue;
      if (firstContentLine < 0) firstContentLine = i;
      final pov = _povHeading.firstMatch(line.trimmed);
      if (pov != null) {
        povCharacter = pov.group(1)!.trim();
        headingTitle = line.trimmed;
        firstContentLine = i + 1;
        break;
      }
      if (_anyHeading.hasMatch(line.trimmed)) {
        headingTitle = line.trimmed;
        firstContentLine = i + 1;
        break;
      }
      break;
    }
    if (povCharacter == null && chapterTitle != null) {
      final titlePov = _povHeading.firstMatch(chapterTitle.trim());
      if (titlePov != null) povCharacter = titlePov.group(1)!.trim();
    }
    final proseSample = firstContentLine >= 0 && firstContentLine < lines.length
        ? text.substring(lines[firstContentLine].start)
        : text;
    final firstPerson = _isFirstPerson(proseSample);
    final String perspective;
    var narratorId = 'narrator';
    var narratorName = 'Narrator';
    if (conversation) {
      perspective = 'MIXED';
    } else if (firstPerson) {
      perspective = 'FIRST_PERSON';
      if (povCharacter != null) {
        narratorId = slug(povCharacter);
        narratorName = povCharacter;
        _register(registry, narratorId, narratorName, 'NARRATOR',
            _genderFor(povCharacter, castGenders, text), const []);
      }
    } else {
      perspective = 'THIRD_PERSON';
      if (povCharacter != null) {
        _register(registry, slug(povCharacter), povCharacter, 'CHARACTER',
            _genderFor(povCharacter, castGenders, text), const []);
      }
    }
    _register(registry, 'narrator', 'Narrator', 'NARRATOR', 'NEUTRAL', const []);

    final segments = <NarrationSegment>[];
    var seq = 0;

    void add({
      required int start,
      required int end,
      required String original,
      required String speech,
      required NarrationSegmentType type,
      required String speakerId,
      required String delivery,
      required double confidence,
    }) {
      if (original.trim().isEmpty) return;
      var sid = speakerId.trim().isEmpty ? 'narrator' : slug(speakerId);
      final member = registry[sid] ??
          NarrationCastMember(
            speakerId: sid,
            displayName: _prettyName(sid),
            roleType: 'CHARACTER',
            gender: 'NEUTRAL',
          );
      registry.putIfAbsent(sid, () => member);
      segments.add(NarrationSegment(
        segmentId: 'ch$chapterIndex-s${seq + 1}',
        documentId: docId,
        chapterId: chapterId,
        chapterIndex: chapterIndex,
        pageNumber: pageNumber,
        epubAnchor: epubAnchor,
        startOffset: start,
        endOffset: end,
        text: original,
        speechText: speech.trim().isEmpty ? original : speech,
        type: type,
        speakerId: sid,
        speakerName: member.displayName,
        speakerGender: member.gender,
        narrativePerspective: perspective,
        deliveryStyle: delivery,
        attributionConfidence: confidence,
        sequenceNumber: seq++,
        provisional: true,
      ));
      if (sid == 'narrator') {
        // Ensure narrator always exists in the cast registry.
      }
    }

    void analyzeProseLine(_Line line) {
      final paragraph = line.trimmed;
      final baseOffset =
          line.start + (line.raw.length - line.raw.trimLeft().length);
      for (final sentence in splitSentencesWithOffsets(paragraph)) {
        final sent = sentence.text;
        if (sent.trim().isEmpty) continue;
        final sentStart = baseOffset + sentence.offset;
        final quotes = _findQuotes(sent);
        if (quotes.isEmpty) {
          var type = docType.startsWith('ACADEMIC')
              ? NarrationSegmentType.academicExplanation
              : NarrationSegmentType.narration;
          if (sent.trim().endsWith('?')) type = NarrationSegmentType.question;
          add(
            start: sentStart,
            end: sentStart + sent.length,
            original: sent,
            speech: sent,
            type: type,
            speakerId: narratorId,
            delivery: _deliveryFor(sent, type, false),
            confidence:
                firstPerson && narratorId != 'narrator' ? 0.85 : 0.98,
          );
          continue;
        }
        var cursor = 0;
        for (final quote in quotes) {
          if (quote.openStart > cursor) {
            final before = sent.substring(cursor, quote.openStart);
            final trimmedBefore = before.trim();
            if (trimmedBefore.isNotEmpty) {
              final bStart = sentStart +
                  cursor +
                  (before.length - before.trimLeft().length);
              final guess = _guessAttribution(trimmedBefore, registry, sent,
                  narratorId, narratorName);
              add(
                start: bStart,
                end: bStart + trimmedBefore.length,
                original: trimmedBefore,
                speech: trimmedBefore,
                type: guess.internal
                    ? NarrationSegmentType.internalMonologue
                    : NarrationSegmentType.narration,
                speakerId: guess.speakerId ?? narratorId,
                delivery: _deliveryFor(
                    trimmedBefore,
                    guess.internal
                        ? NarrationSegmentType.internalMonologue
                        : NarrationSegmentType.narration,
                    guess.internal),
                confidence: guess.speakerId != null ? guess.confidence : 0.95,
              );
            }
          }
          final inner = sent.substring(quote.contentStart, quote.contentEnd);
          final speech = inner.trim();
          if (speech.isNotEmpty) {
            final after = sent.substring(quote.closeEnd).trim();
            final before = sent.substring(0, quote.openStart).trim();
            var guess = _guessAttribution(after, registry, sent, narratorId,
                narratorName);
            if (guess.speakerId == null) {
              guess = _guessAttribution(before, registry, sent, narratorId,
                  narratorName);
            }
            if (guess.speakerId == null) {
              guess = const _Guess(
                  'uncertain', 'Uncertain Speaker', 'NEUTRAL', 0.25, false);
              _register(registry, 'uncertain', 'Uncertain Speaker', 'CHARACTER',
                  'NEUTRAL', const []);
            } else {
              _register(registry, guess.speakerId!, guess.speakerName!,
                  'CHARACTER', guess.gender, const []);
            }
            final quoteStart = sentStart + quote.openStart;
            final quoteEnd = quoteStart + (quote.closeEnd - quote.openStart);
            final original = sent.substring(quote.openStart, quote.closeEnd);
            final type = guess.internal
                ? NarrationSegmentType.internalMonologue
                : NarrationSegmentType.dialogue;
            add(
              start: quoteStart,
              end: quoteEnd,
              original: original,
              speech: speech,
              type: type,
              speakerId: guess.speakerId!,
              delivery: _deliveryFor(speech, type, guess.internal),
              confidence: guess.confidence,
            );
          }
          cursor = quote.closeEnd;
        }
        if (cursor < sent.length) {
          final after = sent.substring(cursor);
          final trimmedAfter = after.trim();
          if (trimmedAfter.isNotEmpty) {
            final aStart = sentStart +
                cursor +
                (after.length - after.trimLeft().length);
            add(
              start: aStart,
              end: aStart + trimmedAfter.length,
              original: trimmedAfter,
              speech: trimmedAfter,
              type: NarrationSegmentType.narration,
              speakerId: narratorId,
              delivery: _deliveryFor(
                  trimmedAfter, NarrationSegmentType.narration, false),
              confidence: 0.95,
            );
          }
        }
      }
    }

    for (final line in lines) {
      if (line.trimmed.isEmpty) continue;
      if (headingTitle != null && line.trimmed == headingTitle) {
        add(
          start: line.start + (line.raw.length - line.raw.trimLeft().length),
          end: line.start + (line.raw.length - line.raw.trimLeft().length) +
              line.trimmed.length,
          original: line.trimmed,
          speech: line.trimmed,
          type: NarrationSegmentType.heading,
          speakerId: 'narrator',
          delivery: 'NEUTRAL',
          confidence: 1.0,
        );
        continue;
      }
      if (conversation) {
        final m = _labeledLine.firstMatch(line.trimmed);
        if (m != null) {
          final speakerName = m.group(1)!.trim();
          final body = m.group(2)!.trim();
          final speakerId = slug(speakerName);
          _register(registry, speakerId, speakerName, 'SPEAKER',
              _genderFor(speakerName, castGenders, text), const []);
          final leading = line.raw.length - line.raw.trimLeft().length;
          final absStart = line.start + leading;
          final type = body.endsWith('?')
              ? NarrationSegmentType.question
              : NarrationSegmentType.answer;
          add(
            start: absStart,
            end: absStart + line.trimmed.length,
            original: line.trimmed,
            speech: body,
            type: type,
            speakerId: speakerId,
            delivery: _deliveryFor(body, type, false),
            confidence: 0.95,
          );
        } else {
          analyzeProseLine(line);
        }
        continue;
      }
      analyzeProseLine(line);
    }

    return SegmenterResult(
      documentType: docType,
      narrativePerspective: perspective,
      povCharacter: povCharacter,
      segments: segments,
      characters: registry.values.toList(),
    );
  }

  static bool validateAlignment(String sourceText, List<NarrationSegment> segments) {
    if (sourceText.trim().isEmpty) return segments.isEmpty;
    final strippedSource = sourceText.replaceAll(RegExp(r'\s+'), '');
    final covered = StringBuffer();
    var cursor = 0;
    for (final seg in segments) {
      if (seg.text.trim().isEmpty) return false;
      if (seg.startOffset < cursor || seg.endOffset > sourceText.length) {
        return false;
      }
      if (sourceText.substring(seg.startOffset, seg.endOffset) != seg.text) {
        return false;
      }
      final gap = sourceText.substring(cursor, seg.startOffset);
      if (gap.trim().isNotEmpty) return false;
      covered.write(seg.text);
      cursor = seg.endOffset;
    }
    if (sourceText.substring(cursor).trim().isNotEmpty) return false;
    return covered.toString().replaceAll(RegExp(r'\s+'), '') == strippedSource;
  }

  /// Validates segments returned by the backend against the chapter source.
  /// Rejects missing, duplicated, rewritten or re-ordered text.
  static List<NarrationSegment>? validateServerSegments(
    String sourceText,
    List<NarrationSegment> segments,
  ) {
    if (segments.isEmpty) return null;
    if (!validateAlignment(sourceText, segments)) return null;
    final sorted = [...segments]
      ..sort((a, b) => a.startOffset.compareTo(b.startOffset));
    return sorted;
  }

  static List<TextChunk> splitIntoChunks(String text, int maxChars) {
    final chunks = <TextChunk>[];
    var start = 0;
    while (start < text.length) {
      var end = (start + maxChars).clamp(0, text.length);
      if (end < text.length) {
        final paragraph = text.lastIndexOf('\n\n', end);
        final sentence = text.lastIndexOf(RegExp(r'[.!?]\s'), end);
        final split = paragraph > start + maxChars ~/ 2
            ? paragraph + 1
            : (sentence > start + maxChars ~/ 2 ? sentence + 1 : -1);
        if (split > start) end = split;
      }
      var s = start;
      while (s < end && text[s].trim().isEmpty) {
        s++;
      }
      if (s < end) chunks.add(TextChunk(s, text.substring(s, end)));
      start = end;
    }
    return chunks;
  }

  static List<_SentenceSpan> splitSentencesWithOffsets(String paragraph) {
    final result = <_SentenceSpan>[];
    var start = 0;
    var i = 0;
    while (i < paragraph.length) {
      final c = paragraph[i];
      final terminator = c == '.' || c == '!' || c == '?' || c == '…';
      if (terminator) {
        var end = i + 1;
        while (end < paragraph.length &&
            (paragraph[end] == '.' ||
                paragraph[end] == '!' ||
                paragraph[end] == '?' ||
                paragraph[end] == '…')) {
          end++;
        }
        while (end < paragraph.length &&
            (paragraph[end] == '"' ||
                paragraph[end] == '”' ||
                paragraph[end] == '’' ||
                paragraph[end] == "'")) {
          end++;
        }
        var abbreviation = false;
        if (c == '.' && end < paragraph.length) {
          final next = paragraph[end];
          final prev = i > 0 ? paragraph[i - 1] : '';
          if (RegExp(r'[A-Za-z]').hasMatch(next) &&
              RegExp(r'[A-Z]').hasMatch(prev)) {
            abbreviation = true;
          }
        }
        final nextStartsSentence =
            end >= paragraph.length || RegExp(r'\s').hasMatch(paragraph[end]);
        if (!abbreviation && nextStartsSentence) {
          final raw = paragraph.substring(start, end);
          final chunk = raw.trim();
          if (chunk.isNotEmpty) {
            final leading = raw.length - raw.trimLeft().length;
            result.add(_SentenceSpan(start + leading, chunk));
          }
          start = end;
          while (start < paragraph.length &&
              RegExp(r'\s').hasMatch(paragraph[start])) {
            start++;
          }
          i = start;
          continue;
        }
        i = end;
        continue;
      }
      i++;
    }
    if (start < paragraph.length) {
      final raw = paragraph.substring(start);
      final tail = raw.trim();
      if (tail.isNotEmpty) {
        final leading = raw.length - raw.trimLeft().length;
        result.add(_SentenceSpan(start + leading, tail));
      }
    }
    return result;
  }

  static List<_QuoteSpan> _findQuotes(String sentence) {
    final quotes = <_QuoteSpan>[];
    var i = 0;
    while (i < sentence.length) {
      final c = sentence[i];
      if (c == '"' || c == '“') {
        var close = sentence.indexOf(c == '“' ? '”' : '"', i + 1);
        if (close < 0 && c == '“') close = sentence.indexOf('"', i + 1);
        if (close < 0) close = sentence.indexOf('”', i + 1);
        if (close > i + 1) {
          quotes.add(_QuoteSpan(i, i + 1, close, close + 1));
          i = close + 1;
          continue;
        }
      }
      i++;
    }
    return quotes;
  }

  static _Guess _guessAttribution(
    String context,
    Map<String, NarrationCastMember> registry,
    String sentence,
    String narratorId,
    String narratorName,
  ) {
    final ctx = context.trim();
    if (ctx.isEmpty) {
      return const _Guess(null, null, 'NEUTRAL', 0.0, false);
    }
    final internal = _internalVerb.hasMatch(ctx);
    final nm = _nameBeforeVerb.firstMatch(ctx);
    if (nm != null) {
      final name = _cleanName(nm.group(1));
      if (name != null) {
        return _Guess(slug(name), name, _genderFor(name, const {}, sentence),
            0.95, internal);
      }
    }
    final vn = _nameAfterVerb.firstMatch(ctx);
    if (vn != null) {
      final name = _cleanName(vn.group(1));
      if (name != null) {
        return _Guess(slug(name), name, _genderFor(name, const {}, sentence),
            0.92, internal);
      }
    }
    final pm = _pronounVerb.firstMatch(ctx);
    if (pm != null) {
      final wanted = pm.group(1)!.toLowerCase() == 'she' ? 'FEMALE' : 'MALE';
      String? foundId;
      String? foundName;
      for (final member in registry.values) {
        if (member.speakerId == 'narrator') continue;
        if (member.gender == wanted) {
          foundId = member.speakerId;
          foundName = member.displayName;
        }
      }
      if (foundId != null) {
        return _Guess(foundId, foundName, wanted, 0.8, internal);
      }
      return _Guess('uncertain', 'Uncertain Speaker', wanted, 0.35, internal);
    }
    return _Guess(null, null, 'NEUTRAL', 0.0, internal);
  }

  static String? _cleanName(String? raw) {
    if (raw == null) return null;
    final name = raw.trim();
    if (name.length < 2 || _stopNames.contains(name)) return null;
    return name;
  }

  static void _register(
    Map<String, NarrationCastMember> registry,
    String id,
    String name,
    String roleType,
    String gender,
    List<String> aliases,
  ) {
    if (id.trim().isEmpty || name.trim().isEmpty) return;
    final existing = registry[id];
    var normalized = _normalizeGender(gender);
    if (normalized == 'NEUTRAL') normalized = _guessGenderByName(name);
    if (existing == null) {
      registry[id] = NarrationCastMember(
        speakerId: id,
        displayName: name,
        roleType: roleType,
        gender: normalized,
        aliases: [...aliases],
      );
    } else if (existing.gender == 'NEUTRAL' && normalized != 'NEUTRAL') {
      registry[id] = existing.copyWith(gender: normalized);
    } else if (aliases.isNotEmpty) {
      final merged = {...existing.aliases, ...aliases}.toList();
      registry[id] = existing.copyWith(aliases: merged);
    }
  }

  static String _normalizeGender(String? raw) {
    final g = (raw ?? '').trim().toUpperCase();
    if (g.startsWith('F') || g == 'WOMAN' || g == 'GIRL') return 'FEMALE';
    if (g.startsWith('M') || g == 'MAN' || g == 'BOY') return 'MALE';
    return 'NEUTRAL';
  }

  static String _guessGenderByName(String name) {
    final lower = name.trim().toLowerCase();
    if (lower.startsWith('mr ') ||
        lower.startsWith('mr.') ||
        lower.startsWith('sir')) {
      return 'MALE';
    }
    if (lower.startsWith('mrs') ||
        lower.startsWith('ms') ||
        lower.startsWith('miss') ||
        lower.startsWith('lady')) {
      return 'FEMALE';
    }
    return _knownGenders[lower.split(RegExp(r'\s+')).first] ?? 'NEUTRAL';
  }

  static String _genderFor(
    String name,
    Map<String, String> castGenders,
    String text,
  ) {
    final fromCast = castGenders[slug(name)];
    if (fromCast != null && fromCast != 'NEUTRAL') return fromCast;
    final byName = _guessGenderByName(name);
    if (byName != 'NEUTRAL') return byName;
    if (text.isNotEmpty) {
      final near = RegExp(
          '\\b${RegExp.escape(name)}\\b[^.!?]{0,80}\\b(she|her|hers)\\b');
      if (near.hasMatch(text)) return 'FEMALE';
      final nearMale =
          RegExp('\\b${RegExp.escape(name)}\\b[^.!?]{0,80}\\b(he|him|his)\\b');
      if (nearMale.hasMatch(text)) return 'MALE';
    }
    return 'NEUTRAL';
  }

  static String _deliveryFor(
    String text,
    NarrationSegmentType type,
    bool internal,
  ) {
    if (internal || type == NarrationSegmentType.internalMonologue) {
      return 'INTERNAL_THOUGHT';
    }
    if (type == NarrationSegmentType.heading) return 'NEUTRAL';
    final trimmed = text.trim();
    final lower = trimmed.toLowerCase();
    if (lower.contains('whisper') || lower.contains('murmur')) return 'WHISPER';
    if (trimmed.endsWith('?')) return 'QUESTION';
    var letters = 0;
    var upper = 0;
    for (final rune in trimmed.runes) {
      final c = String.fromCharCode(rune);
      if (RegExp(r'[A-Za-z]').hasMatch(c)) {
        letters++;
        if (c == c.toUpperCase()) upper++;
      }
    }
    if (letters >= 4 && upper * 10 >= letters * 8) return 'SHOUTING';
    if (trimmed.endsWith('!')) {
      if (lower.contains('angry') ||
          lower.contains('hate') ||
          lower.contains('stop')) {
        return 'ANGRY';
      }
      if (lower.contains('run') ||
          lower.contains('help') ||
          lower.contains('look')) {
        return 'FEAR';
      }
      return 'EXCITED';
    }
    if (lower.contains('sad') ||
        lower.contains('tears') ||
        lower.contains('cried')) {
      return 'SAD';
    }
    if (lower.contains('laughed') || lower.contains('joked')) return 'HUMOROUS';
    if (trimmed.endsWith('.') && letters > 80) return 'SERIOUS';
    return 'NEUTRAL';
  }

  static bool _isFirstPerson(String text) {
    if (text.trim().isEmpty) return false;
    final sample = text.length > 12000 ? text.substring(0, 12000) : text;
    final unquoted =
        sample.replaceAll(RegExp(r'["“][^"”]{0,2000}["”]'), ' ');
    final firstU = RegExp(r'\b(I|me|my|mine|myself)\b').allMatches(unquoted).length;
    final words = unquoted.split(RegExp(r'\s+')).length.clamp(1, 1 << 30);
    final minimum = words < 25 ? 1 : 2;
    return firstU >= minimum && firstU * 100 >= words * 2;
  }

  static String _prettyName(String id) {
    final parts = id.split('_').where((p) => p.isNotEmpty);
    return parts.isEmpty
        ? 'Narrator'
        : parts
            .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
            .join(' ');
  }

  static List<_Line> _splitLines(String text) {
    final lines = <_Line>[];
    var start = 0;
    for (var i = 0; i <= text.length; i++) {
      if (i == text.length || text[i] == '\n') {
        var end = i > start && text[i - 1] == '\r' ? i - 1 : i;
        if (end < start) end = start;
        final raw = text.substring(start, end.clamp(start, text.length));
        lines.add(_Line(start, end, raw, raw.trim()));
        start = i + 1;
      }
    }
    return lines;
  }
}

class _Line {
  final int start;
  final int end;
  final String raw;
  final String trimmed;
  const _Line(this.start, this.end, this.raw, this.trimmed);
}

class _SentenceSpan {
  final int offset;
  final String text;
  const _SentenceSpan(this.offset, this.text);
}

class _QuoteSpan {
  final int openStart;
  final int contentStart;
  final int contentEnd;
  final int closeEnd;
  const _QuoteSpan(
      this.openStart, this.contentStart, this.contentEnd, this.closeEnd);
}

class _Guess {
  final String? speakerId;
  final String? speakerName;
  final String gender;
  final double confidence;
  final bool internal;
  const _Guess(this.speakerId, this.speakerName, this.gender, this.confidence,
      this.internal);
}
