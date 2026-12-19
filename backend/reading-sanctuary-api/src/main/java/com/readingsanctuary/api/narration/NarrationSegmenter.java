package com.readingsanctuary.api.narration;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Deterministic document structure and dialogue segmenter.
 *
 * It is used as the offline/low-cost analyzer and as the validation fallback
 * for AI responses. Every segment keeps exact offsets into the original source
 * text and covers the source without rewriting, dropping or reordering text.
 */
public final class NarrationSegmenter {

    private NarrationSegmenter() {}

    public record ChapterInput(
            String documentId,
            int chapterIndex,
            String chapterId,
            Integer pageNumber,
            String epubAnchor,
            String sourceText,
            String documentType,
            List<Map<String, String>> cast,
            String chapterTitle) {
        public ChapterInput(String documentId, int chapterIndex, String chapterId, Integer pageNumber,
                            String epubAnchor, String sourceText, String documentType,
                            List<Map<String, String>> cast) {
            this(documentId, chapterIndex, chapterId, pageNumber, epubAnchor, sourceText, documentType, cast, null);
        }
    }

    public record Result(
            String documentType,
            String narrativePerspective,
            String povCharacter,
            List<Map<String, Object>> segments,
            List<Map<String, Object>> characters) {}

    private static final Pattern LABELED_LINE = Pattern.compile(
            "^\\s*([A-Z][A-Za-z0-9 .'\\-]{0,29}):\\s+(.+)$", Pattern.DOTALL);
    private static final Pattern POV_HEADING = Pattern.compile(
            "(?i)^\\s*chapter\\s+[0-9ivxlcdm]+\\s*[—–:\\-]\\s*([A-Z][A-Za-z .'\\-]{1,30})\\s*$");
    private static final Pattern ANY_CHAPTER_HEADING = Pattern.compile(
            "(?i)^\\s*(chapter|part|section|unit|lesson|prologue|epilogue)\\b[^\\n]{0,60}$");
    private static final Pattern ATTRIBUTION_VERBS = Pattern.compile(
            "(?i)\\b(said|replied|asked|whispered|shouted|answered|murmured|cried|exclaimed|added|continued|muttered|yelled|snapped|laughed|breathed|called|responded|thought|wondered|realized|remembered|imagined|mused|sighed)\\b");
    private static final Pattern NAME = Pattern.compile("\\b([A-Z][a-z]{1,20}(?:\\s+[A-Z][a-z]{1,20})?)\\b");
    private static final Pattern SCIENTIFIC = Pattern.compile(
            "\\b(H2O|CO2|NaCl|H2SO4|HCl|NH3|CH4|NaOH|CaCO3|ΔH|ΔG|[A-Z][a-z]?[₀-₉]+|[⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]|\\d+\\s*°\\s*[CF])\\b");
    private static final Pattern RESEARCH = Pattern.compile(
            "(?im)^\\s*(abstract|introduction|methodology|methods|results|discussion|conclusion|references)\\s*$");

    private static final Set<String> STOP_NAMES = Set.of(
            "The", "A", "An", "I", "He", "She", "It", "They", "We", "You", "But", "And",
            "Then", "When", "While", "After", "Before", "Chapter", "Narrator", "Teacher",
            "Student", "Question", "Answer", "Why", "What", "Who", "Where", "Yes", "No",
            "This", "That", "There", "Here", "His", "Her", "Their", "Our", "My", "As",
            "At", "In", "On", "For", "To", "Of", "With", "From", "If", "So", "Now",
            "Not", "All", "One", "Some", "Many", "Each", "Every", "Because", "Although",
            "However", "Therefore", "Notice", "Example", "Summary", "Note");

    private static final Map<String, String> KNOWN_GENDERS = new LinkedHashMap<>();
    static {
        for (String n : List.of("tara", "emma", "olivia", "sophia", "ava", "mia", "isabella",
                "charlotte", "amelia", "harper", "evelyn", "abigail", "emily", "elizabeth", "mia",
                "ella", "scarlett", "grace", "chloe", "victoria", "riley", "aria", "lily", "zoe",
                "hannah", "layla", "nora", "maya", "priya", "ananya", "sara", "sarah", "mary",
                "jane", "rose", "alice", "clara", "luna", "anna", "elena", "nina", "kate",
                "catherine", "margaret", "lucy", "susan", "diana")) {
            KNOWN_GENDERS.put(n, "FEMALE");
        }
        for (String n : List.of("john", "james", "michael", "robert", "david", "william", "richard",
                "joseph", "thomas", "charles", "christopher", "daniel", "matthew", "anthony", "mark",
                "donald", "steven", "paul", "andrew", "joshua", "kenneth", "kevin", "brian", "george",
                "edward", "ronald", "timothy", "jason", "jeffrey", "ryan", "jacob", "gary", "nicholas",
                "eric", "jonathan", "stephen", "larry", "justin", "scott", "brandon", "benjamin",
                "samuel", "raymond", "gregory", "frank", "alexander", "patrick", "jack", "dennis",
                "jerry", "tyler", "aaron", "henry", "arthur", "liam", "noah", "ethan", "lucas",
                "mason", "logan", "oliver", "elijah", "alex", "leo", "max", "adam")) {
            KNOWN_GENDERS.put(n, "MALE");
        }
    }

    public static String slug(String name) {
        if (name == null || name.isBlank()) return "narrator";
        String s = name.trim().toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "_");
        s = s.replaceAll("^_+|_+$", "");
        return s.isEmpty() ? "narrator" : s;
    }

    public static String sha256(String value) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] dig = md.digest((value == null ? "" : value).getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder();
            for (byte b : dig) sb.append(String.format("%02x", b));
            return sb.toString();
        } catch (Exception e) {
            return Integer.toHexString((value == null ? "" : value).hashCode());
        }
    }

    public static String detectDocumentType(String text, String hint) {
        if (hint != null && !hint.isBlank() && !"UNKNOWN".equalsIgnoreCase(hint)) {
            return hint.trim().toUpperCase(Locale.ROOT);
        }
        if (text == null || text.isBlank()) return "UNKNOWN";
        String sampled = text.length() > 24000 ? text.substring(0, 24000) : text;
        int labeled = 0;
        Set<String> labeledSpeakers = new LinkedHashSet<>();
        for (String line : sampled.split("\\r?\\n")) {
            Matcher m = LABELED_LINE.matcher(line.trim());
            if (m.matches()) {
                labeled++;
                labeledSpeakers.add(slug(m.group(1)));
                if (labeled >= 2 && labeledSpeakers.size() >= 2) break;
            }
        }
        if (labeled >= 2 && labeledSpeakers.size() >= 2) return "CONVERSATION";
        int sci = countMatches(SCIENTIFIC, sampled);
        String lower = sampled.toLowerCase(Locale.ROOT);
        boolean academicKeyword = lower.contains("chemistry") || lower.contains("chemical")
                || lower.contains("equation") || lower.contains("atom") || lower.contains("molecule")
                || lower.contains("notes") || lower.contains("theorem");
        if (sci >= 2 || (sci >= 1 && academicKeyword)) {
            return lower.contains("chem") || lower.contains("atom") || lower.contains("bond")
                    ? "ACADEMIC_CHEMISTRY" : "ACADEMIC";
        }
        if (RESEARCH.matcher(sampled).find()) return "RESEARCH";
        boolean hasQuotes = sampled.indexOf('"') >= 0 || sampled.indexOf('“') >= 0;
        if (ANY_CHAPTER_HEADING.matcher(sampled).find() || hasQuotes) return "FICTION";
        return "NON_FICTION";
    }

    private static int countMatches(Pattern p, String text) {
        Matcher m = p.matcher(text);
        int count = 0;
        while (m.find() && count < 20) count++;
        return count;
    }

    /** Analyze and segment a chapter/page of source text. */
    public static Result segment(ChapterInput input) {
        String text = input.sourceText() == null ? "" : input.sourceText();
        String documentType = detectDocumentType(text, input.documentType());
        if (text.isBlank()) {
            return new Result(documentType, "THIRD_PERSON", null, List.of(), List.of());
        }
        String docId = input.documentId() == null || input.documentId().isBlank()
                ? "doc" : input.documentId();
        String chapterId = input.chapterId() == null || input.chapterId().isBlank()
                ? "chapter-" + input.chapterIndex() : input.chapterId();

        Map<String, Map<String, Object>> registry = new LinkedHashMap<>();
        Map<String, String> castGenders = new LinkedHashMap<>();
        if (input.cast() != null) {
            for (Map<String, String> member : input.cast()) {
                String name = firstNonBlank(member.get("displayName"), member.get("name"), member.get("speakerId"));
                if (name == null) continue;
                String id = firstNonBlank(member.get("speakerId"), slug(name));
                castGenders.put(slug(name), normalizeGender(member.get("gender")));
                castGenders.put(id, normalizeGender(member.get("gender")));
                registerCharacter(registry, id, name, firstNonBlank(member.get("roleType"), "CHARACTER"),
                        normalizeGender(member.get("gender")), 0.95, member.get("aliases"));
            }
        }

        List<Line> lines = splitLines(text);
        List<Map<String, Object>> segments = new ArrayList<>();

        // Pass 1: conversation detection using labeled lines.
        int labeledLines = 0;
        Set<String> labeledSpeakers = new LinkedHashSet<>();
        for (Line line : lines) {
            Matcher m = LABELED_LINE.matcher(line.trimmed);
            if (m.matches() && line.trimmed.length() <= 600) {
                labeledLines++;
                labeledSpeakers.add(slug(m.group(1)));
            }
        }
        boolean conversation = labeledLines >= 2 && labeledSpeakers.size() >= 2;

        // Pass 2: chapter heading / POV detection.
        String povCharacter = null;
        String headingTitle = null;
        int firstContentLine = -1;
        for (int i = 0; i < lines.size(); i++) {
            Line line = lines.get(i);
            if (line.trimmed.isEmpty()) continue;
            if (firstContentLine < 0) firstContentLine = i;
            Matcher pov = POV_HEADING.matcher(line.trimmed);
            if (pov.matches()) {
                povCharacter = pov.group(1).trim();
                headingTitle = line.trimmed;
                firstContentLine = i + 1;
                break;
            }
            if (ANY_CHAPTER_HEADING.matcher(line.trimmed).matches()) {
                headingTitle = line.trimmed;
                firstContentLine = i + 1;
                break;
            }
            break;
        }
        if (povCharacter == null && input.chapterTitle() != null) {
            Matcher titlePov = POV_HEADING.matcher(input.chapterTitle().trim());
            if (titlePov.matches()) povCharacter = titlePov.group(1).trim();
        }

        String proseSample = firstContentLine >= 0 && firstContentLine < lines.size()
                ? text.substring(lines.get(firstContentLine).start) : text;
        boolean firstPerson = isFirstPerson(proseSample);
        String perspective;
        String narratorId = "narrator";
        String narratorName = "Narrator";
        if (conversation) {
            perspective = "MIXED";
        } else if (firstPerson) {
            perspective = "FIRST_PERSON";
            if (povCharacter != null) {
                narratorId = slug(povCharacter);
                narratorName = povCharacter;
                registerCharacter(registry, narratorId, narratorName, "NARRATOR",
                        genderFor(povCharacter, castGenders, text), 0.9, null);
            } else {
                narratorId = "narrator";
                narratorName = "Narrator";
            }
        } else {
            perspective = "THIRD_PERSON";
            if (povCharacter != null) {
                // Third-person viewpoint character keeps the narrator voice.
                registerCharacter(registry, slug(povCharacter), povCharacter, "CHARACTER",
                        genderFor(povCharacter, castGenders, text), 0.7, null);
            }
        }
        registerCharacter(registry, "narrator", "Narrator", "NARRATOR", "NEUTRAL", 1.0, null);

        for (int li = 0; li < lines.size(); li++) {
            Line line = lines.get(li);
            if (line.trimmed.isEmpty()) continue;
            boolean isHeading = line.trimmed.equals(headingTitle);
            if (isHeading) {
                addSegment(segments, input, docId, chapterId, line.start, line.end, line.trimmed,
                        line.trimmed, "HEADING", "narrator", perspective, "NEUTRAL", 1.0);
                continue;
            }
            if (conversation) {
                Matcher m = LABELED_LINE.matcher(line.trimmed);
                if (m.matches()) {
                    String speakerName = m.group(1).trim();
                    String body = m.group(2).trim();
                    String speakerId = slug(speakerName);
                    registerCharacter(registry, speakerId, speakerName, "SPEAKER",
                            genderFor(speakerName, castGenders, text), 0.95, null);
                    int leading = line.raw.length() - line.raw.stripLeading().length();
                    int absStart = line.start + leading;
                    String type = body.endsWith("?") ? "QUESTION" : "ANSWER";
                    addSegment(segments, input, docId, chapterId, absStart,
                            absStart + line.trimmed.length(), line.trimmed, body, type, speakerId,
                            "CONVERSATION", deliveryFor(body, type, false), 0.95);
                } else {
                    analyzeProseLine(segments, input, docId, chapterId, line, text, documentType,
                            perspective, narratorId, narratorName, registry, castGenders, firstPerson,
                            false);
                }
                continue;
            }
            analyzeProseLine(segments, input, docId, chapterId, line, text, documentType,
                    perspective, narratorId, narratorName, registry, castGenders, firstPerson,
                    false);
        }

        // Assign sequence numbers and final segment ids.
        for (int i = 0; i < segments.size(); i++) {
            Map<String, Object> seg = segments.get(i);
            seg.put("sequenceNumber", i);
            seg.put("segmentId", "ch" + input.chapterIndex() + "-s" + (i + 1));
            Map<String, Object> speaker = registry.get(String.valueOf(seg.get("speakerId")));
            if (speaker == null) {
                speaker = registry.get("narrator");
            }
            seg.put("speaker", speaker == null ? "Narrator" : speaker.get("name"));
            seg.put("speakerGender", speaker == null ? "NEUTRAL" : speaker.get("gender"));
            seg.put("deliveryStyle", seg.get("deliveryStyle"));
            seg.put("narrativePerspective", perspective);
            seg.put("chapterIndex", input.chapterIndex());
            seg.put("chapterId", chapterId);
            seg.put("pageNumber", input.pageNumber());
            seg.put("epubAnchor", input.epubAnchor());
            seg.put("documentId", docId);
        }

        return new Result(documentType, perspective, povCharacter, segments,
                new ArrayList<>(registry.values()));
    }

    private static void analyzeProseLine(
            List<Map<String, Object>> segments,
            ChapterInput input,
            String docId,
            String chapterId,
            Line line,
            String fullText,
            String documentType,
            String perspective,
            String narratorId,
            String narratorName,
            Map<String, Map<String, Object>> registry,
            Map<String, String> castGenders,
            boolean firstPerson,
            boolean forceInternal) {
        String paragraph = line.trimmed;
        int baseOffset = line.start + (line.raw.length() - line.raw.stripLeading().length());
        List<Span> sentences = splitSentences(paragraph);
        for (Span sentence : sentences) {
            String sent = sentence.text;
            if (sent.isBlank()) continue;
            int sentStart = baseOffset + sentence.start;
            List<QuoteSpan> quotes = findQuotes(sent);
            if (quotes.isEmpty()) {
                String speakerId = narratorId;
                String type = documentType.startsWith("ACADEMIC")
                        ? (sent.endsWith("?") ? "QUESTION" : "ACADEMIC_EXPLANATION")
                        : (firstPerson ? "NARRATION" : "NARRATION");
                if (sent.endsWith("?")) type = "QUESTION";
                addSegment(segments, input, docId, chapterId, sentStart, sentStart + sent.length(),
                        sent, sent, type, speakerId, perspective,
                        deliveryFor(sent, type, false), firstPerson && !"narrator".equals(speakerId) ? 0.85 : 0.98);
                continue;
            }
            // Process narration and quoted dialogue in original order.
            int cursor = 0;
            for (QuoteSpan quote : quotes) {
                if (quote.openStart > cursor) {
                    String before = sent.substring(cursor, quote.openStart);
                    String trimmedBefore = before.strip();
                    if (!trimmedBefore.isEmpty()) {
                        int bStart = sentStart + cursor + (before.length() - before.stripLeading().length());
                        SpeakerGuess guess = guessAttribution(trimmedBefore, true, sent, registry,
                                castGenders, narratorId, narratorName);
                        String type = guess.internal ? "INTERNAL_MONOLOGUE" : "NARRATION";
                        addSegment(segments, input, docId, chapterId, bStart, bStart + trimmedBefore.length(),
                                trimmedBefore, trimmedBefore, type,
                                guess.speakerId != null ? guess.speakerId : narratorId,
                                perspective, deliveryFor(trimmedBefore, type, false),
                                guess.speakerId != null ? guess.confidence : 0.95);
                    }
                }
                String inner = sent.substring(quote.contentStart, quote.contentEnd);
                String speech = inner.strip();
                if (!speech.isEmpty()) {
                    String after = sent.substring(quote.closeEnd).strip();
                    String before = sent.substring(0, quote.openStart).strip();
                    SpeakerGuess guess = guessAttribution(after, false, sent, registry, castGenders,
                            narratorId, narratorName);
                    if (guess.speakerId == null) {
                        guess = guessAttribution(before, true, sent, registry, castGenders,
                                narratorId, narratorName);
                    }
                    if (guess.speakerId != null) {
                        registerCharacter(registry, guess.speakerId, guess.speakerName,
                                "CHARACTER", guess.gender, guess.confidence, null);
                    } else {
                        guess = new SpeakerGuess("uncertain", "Uncertain Speaker", "NEUTRAL",
                                0.25, false);
                        registerCharacter(registry, "uncertain", "Uncertain Speaker", "CHARACTER",
                                "NEUTRAL", 0.25, null);
                    }
                    // Exact offsets cover the quote marks; speechText excludes only the quote marks.
                    int quoteStart = sentStart + quote.openStart;
                    int quoteEnd = quoteStart + (quote.closeEnd - quote.openStart);
                    String original = sent.substring(quote.openStart, quote.closeEnd);
                    String type = guess.internal ? "INTERNAL_MONOLOGUE" : "DIALOGUE";
                    addSegment(segments, input, docId, chapterId, quoteStart, quoteEnd,
                            original, speech, type, guess.speakerId, perspective,
                            deliveryFor(speech, type, guess.internal), guess.confidence);
                }
                cursor = quote.closeEnd;
            }
            if (cursor < sent.length()) {
                String after = sent.substring(cursor);
                String trimmedAfter = after.strip();
                if (!trimmedAfter.isEmpty()) {
                    int aStart = sentStart + cursor + (after.length() - after.stripLeading().length());
                    addSegment(segments, input, docId, chapterId, aStart, aStart + trimmedAfter.length(),
                            trimmedAfter, trimmedAfter, "NARRATION", narratorId, perspective,
                            deliveryFor(trimmedAfter, "NARRATION", false), 0.95);
                }
            }
        }
    }

    private record SpeakerGuess(String speakerId, String speakerName, String gender,
                                double confidence, boolean internal) {}

    private static SpeakerGuess guessAttribution(
            String context, boolean beforeQuote, String sentence,
            Map<String, Map<String, Object>> registry, Map<String, String> castGenders,
            String narratorId, String narratorName) {
        String ctx = context == null ? "" : context.trim();
        if (ctx.isEmpty()) return new SpeakerGuess(null, null, "NEUTRAL", 0.0, false);
        boolean internal = Pattern.compile("(?i)\\b(thought|wondered|realized|remembered|imagined|mused)\\b")
                .matcher(ctx).find();
        String lower = ctx.toLowerCase(Locale.ROOT);
        List<String> verbs = new ArrayList<>();
        Matcher vm = ATTRIBUTION_VERBS.matcher(ctx);
        while (vm.find()) verbs.add(vm.group(1).toLowerCase(Locale.ROOT));

        // "Name verb" or "Name, verb"
        Matcher nm = Pattern.compile("\\b([A-Z][a-z]{1,20}(?:\\s+[A-Z][a-z]{1,20})?)\\s*,?\\s*(?:"
                + String.join("|", List.of("said", "replied", "asked", "whispered", "shouted",
                "answered", "murmured", "cried", "exclaimed", "added", "continued", "muttered",
                "yelled", "snapped", "laughed", "breathed", "called", "responded", "thought",
                "wondered", "realized", "remembered", "imagined", "mused", "sighed")) + ")\\b")
                .matcher(ctx);
        if (nm.find()) {
            String name = cleanName(nm.group(1));
            if (name != null) {
                return new SpeakerGuess(slug(name), name,
                        genderFor(name, castGenders, sentence), 0.95, internal);
            }
        }
        // "verb Name" (e.g. "said Tara")
        Matcher vn = Pattern.compile("(?i)\\b(?:said|replied|asked|whispered|shouted|answered|"
                + "murmured|cried|exclaimed|added|continued|muttered|yelled|snapped|called|responded)\\s+([A-Z][a-z]{1,20})\\b")
                .matcher(ctx);
        if (vn.find()) {
            String name = cleanName(vn.group(1));
            if (name != null) {
                return new SpeakerGuess(slug(name), name,
                        genderFor(name, castGenders, sentence), 0.92, internal);
            }
        }
        // Pronoun attribution: resolve from the most recent registered character with matching gender.
        Matcher pm = Pattern.compile("(?i)\\b(he|she)\\b\\s*,?\\s*(?:said|replied|asked|whispered|shouted|answered|murmured|cried|exclaimed|added|continued|thought)\\b")
                .matcher(ctx);
        if (pm.find()) {
            String wanted = "she".equalsIgnoreCase(pm.group(1)) ? "FEMALE" : "MALE";
            String found = null;
            String foundName = null;
            for (Map<String, Object> member : registry.values()) {
                if ("NARRATOR".equals(member.get("roleType")) && "narrator".equals(member.get("speakerId"))) {
                    continue;
                }
                if (wanted.equals(member.get("gender"))) {
                    found = String.valueOf(member.get("speakerId"));
                    foundName = String.valueOf(member.get("name"));
                }
            }
            if (found != null) {
                return new SpeakerGuess(found, foundName, wanted, 0.8, internal);
            }
            return new SpeakerGuess("uncertain", "Uncertain Speaker", wanted, 0.35, internal);
        }
        if (!verbs.isEmpty() && !beforeQuote) {
            // Attribution verb without an identifiable speaker.
            return new SpeakerGuess(null, null, "NEUTRAL", 0.0, internal);
        }
        return new SpeakerGuess(null, null, "NEUTRAL", 0.0, internal);
    }

    private static String cleanName(String raw) {
        if (raw == null) return null;
        String name = raw.trim();
        if (STOP_NAMES.contains(name)) return null;
        if (name.length() < 2) return null;
        return name;
    }

    private static void addSegment(
            List<Map<String, Object>> segments,
            ChapterInput input,
            String docId,
            String chapterId,
            int startOffset,
            int endOffset,
            String originalText,
            String speechText,
            String type,
            String speakerId,
            String perspective,
            String deliveryStyle,
            double confidence) {
        if (originalText == null || originalText.strip().isEmpty()) return;
        if (speakerId == null || speakerId.isBlank()) speakerId = "narrator";
        Map<String, Object> seg = new LinkedHashMap<>();
        seg.put("documentId", docId);
        seg.put("chapterId", chapterId);
        seg.put("chapterIndex", input.chapterIndex());
        seg.put("pageNumber", input.pageNumber());
        seg.put("epubAnchor", input.epubAnchor());
        seg.put("startOffset", startOffset);
        seg.put("endOffset", endOffset);
        seg.put("text", originalText);
        seg.put("speechText", speechText == null ? originalText : speechText);
        seg.put("textSha256", sha256(originalText));
        seg.put("segmentType", type);
        seg.put("speakerId", slug(speakerId));
        seg.put("narrativePerspective", perspective);
        seg.put("deliveryStyle", deliveryStyle);
        seg.put("attributionConfidence", confidence);
        seg.put("analysisStatus", "PROVISIONAL");
        segments.add(seg);
    }

    private static void registerCharacter(
            Map<String, Map<String, Object>> registry,
            String id,
            String name,
            String roleType,
            String gender,
            double confidence,
            Object aliases) {
        if (id == null || id.isBlank() || name == null) return;
        Map<String, Object> existing = registry.get(id);
        if (existing == null) {
            Map<String, Object> member = new LinkedHashMap<>();
            member.put("speakerId", id);
            member.put("name", name);
            member.put("roleType", roleType == null ? "CHARACTER" : roleType);
            String g = normalizeGender(gender);
            if ("NEUTRAL".equals(g)) g = guessGenderByName(name);
            member.put("gender", g);
            member.put("confidence", confidence);
            member.put("aliases", new ArrayList<String>());
            registry.put(id, member);
        } else {
            String g = normalizeGender(gender);
            if ("NEUTRAL".equals(existing.get("gender")) && !"NEUTRAL".equals(g)) {
                existing.put("gender", g);
            }
            if (confidence > ((Number) existing.getOrDefault("confidence", 0.0)).doubleValue()) {
                existing.put("confidence", confidence);
            }
        }
        if (aliases instanceof List<?> list) {
            @SuppressWarnings("unchecked")
            List<String> existingAliases = (List<String>) existing.get("aliases");
            for (Object a : list) {
                if (a != null && !a.toString().isBlank() && !existingAliases.contains(a.toString())) {
                    existingAliases.add(a.toString());
                }
            }
        }
    }

    private static String normalizeGender(String gender) {
        if (gender == null) return "NEUTRAL";
        String g = gender.trim().toUpperCase(Locale.ROOT);
        if (g.startsWith("F") || g.equals("WOMAN") || g.equals("GIRL")) return "FEMALE";
        if (g.startsWith("M") || g.equals("MAN") || g.equals("BOY")) return "MALE";
        return "NEUTRAL";
    }

    private static String guessGenderByName(String name) {
        if (name == null) return "NEUTRAL";
        String lower = name.trim().toLowerCase(Locale.ROOT);
        if (lower.startsWith("mr ") || lower.startsWith("mr.") || lower.startsWith("sir")) return "MALE";
        if (lower.startsWith("mrs") || lower.startsWith("ms") || lower.startsWith("miss")
                || lower.startsWith("lady")) return "FEMALE";
        String first = lower.split("\\s+")[0];
        return KNOWN_GENDERS.getOrDefault(first, "NEUTRAL");
    }

    private static String genderFor(String name, Map<String, String> castGenders, String text) {
        String slugName = slug(name);
        String fromCast = castGenders.get(slugName);
        if (fromCast != null && !"NEUTRAL".equals(fromCast)) return fromCast;
        String byName = guessGenderByName(name);
        if (!"NEUTRAL".equals(byName)) return byName;
        // Conservative pronoun proximity check near the name.
        if (text != null) {
            Pattern near = Pattern.compile("\\b" + Pattern.quote(name)
                    + "\\b[^.!?]{0,80}\\b(she|her|hers)\\b");
            if (near.matcher(text).find()) return "FEMALE";
            Pattern nearMale = Pattern.compile("\\b" + Pattern.quote(name)
                    + "\\b[^.!?]{0,80}\\b(he|him|his)\\b");
            if (nearMale.matcher(text).find()) return "MALE";
        }
        return "NEUTRAL";
    }

    private static String deliveryFor(String text, String type, boolean internal) {
        if (internal || "INTERNAL_MONOLOGUE".equals(type)) return "INTERNAL_THOUGHT";
        if (text == null) return "NEUTRAL";
        String trimmed = text.trim();
        String lower = trimmed.toLowerCase(Locale.ROOT);
        if (lower.contains("whisper") || lower.contains("murmur")) return "WHISPER";
        if (trimmed.endsWith("?")) return "QUESTION";
        int letters = 0;
        int upper = 0;
        for (int i = 0; i < trimmed.length(); i++) {
            char c = trimmed.charAt(i);
            if (Character.isLetter(c)) {
                letters++;
                if (Character.isUpperCase(c)) upper++;
            }
        }
        if (letters >= 4 && upper * 10 >= letters * 8) return "SHOUTING";
        if (trimmed.endsWith("!")) {
            if (lower.contains("angry") || lower.contains("hate") || lower.contains("stop")) return "ANGRY";
            if (lower.contains("run") || lower.contains("help") || lower.contains("look")) return "FEAR";
            return "EXCITED";
        }
        if (lower.contains("sad") || lower.contains("tears") || lower.contains("cried")) return "SAD";
        if (lower.contains("laughed") || lower.contains("joked")) return "HUMOROUS";
        if (trimmed.endsWith(".") && letters > 80) return "SERIOUS";
        return "NEUTRAL";
    }

    private static boolean isFirstPerson(String text) {
        if (text == null || text.isBlank()) return false;
        String sample = text.length() > 12000 ? text.substring(0, 12000) : text;
        int first = 0;
        Matcher fm = Pattern.compile("(?i)\\b(I|me|my|mine|myself|we|us|our)\\b").matcher(sample);
        while (fm.find()) first++;
        int third = 0;
        Matcher tm = Pattern.compile("(?i)\\b(he|she|they|him|her|them|his|their)\\b").matcher(sample);
        while (tm.find()) third++;
        // Dialogue quotes can contain "I"; ignore quoted spans for the ratio.
        String unquoted = sample.replaceAll("[\"“][^\"”]{0,2000}[\"”]", " ");
        int firstU = 0;
        Matcher fu = Pattern.compile("(?i)\\b(I|me|my|mine|myself)\\b").matcher(unquoted);
        while (fu.find()) firstU++;
        int words = Math.max(1, unquoted.split("\\s+").length);
        int minimumFirstPerson = words < 25 ? 1 : 2;
        return firstU >= minimumFirstPerson && firstU * 100 >= words * 2;
    }

    /** Validate that segments align exactly to the source without gaps or rewrites. */
    public static boolean validateAlignment(String sourceText, List<Map<String, Object>> segments) {
        if (sourceText == null) return false;
        if (segments == null) return false;
        String strippedSource = stripWhitespace(sourceText);
        if (strippedSource.isEmpty()) return segments.isEmpty();
        StringBuilder covered = new StringBuilder();
        int cursor = 0;
        for (Map<String, Object> seg : segments) {
            Object rawText = seg.get("text");
            if (!(rawText instanceof String text) || text.isBlank()) return false;
            int idx = sourceText.indexOf(text, cursor);
            if (idx < 0) return false;
            String gap = sourceText.substring(cursor, idx);
            if (!gap.strip().isEmpty()) return false;
            covered.append(text);
            cursor = idx + text.length();
        }
        if (!sourceText.substring(cursor).strip().isEmpty()) return false;
        return stripWhitespace(covered.toString()).equals(strippedSource);
    }

    public static String stripWhitespace(String value) {
        return value == null ? "" : value.replaceAll("\\s+", "");
    }

    /** Re-index AI segments against the source. Returns null when they are unsafe to use. */
    public static List<Map<String, Object>> alignAiSegments(
            String sourceText,
            List<Map<String, Object>> aiSegments,
            Result deterministic,
            String documentId,
            int chapterIndex,
            String chapterId,
            Integer pageNumber,
            String epubAnchor) {
        if (aiSegments == null || aiSegments.isEmpty()) return null;
        List<Map<String, Object>> aligned = new ArrayList<>();
        int cursor = 0;
        int seq = 0;
        for (Map<String, Object> ai : aiSegments) {
            String text = firstNonBlank(
                    ai.get("text") == null ? null : ai.get("text").toString(),
                    ai.get("sourceText") == null ? null : ai.get("sourceText").toString());
            if (text == null || text.isBlank()) continue;
            int idx = sourceText.indexOf(text, cursor);
            if (idx < 0) return null;
            if (!sourceText.substring(cursor, idx).strip().isEmpty()) return null;
            Map<String, Object> seg = new LinkedHashMap<>();
            seg.put("documentId", documentId);
            seg.put("chapterId", chapterId);
            seg.put("chapterIndex", chapterIndex);
            seg.put("pageNumber", pageNumber);
            seg.put("epubAnchor", epubAnchor);
            seg.put("startOffset", idx);
            seg.put("endOffset", idx + text.length());
            seg.put("text", text);
            String speechText = firstNonBlank(
                    ai.get("speechText") == null ? null : ai.get("speechText").toString(),
                    text);
            seg.put("speechText", speechText);
            seg.put("textSha256", sha256(text));
            String type = firstNonBlank(ai.get("segmentType") == null ? null : ai.get("segmentType").toString(),
                    ai.get("type") == null ? null : ai.get("type").toString(), "NARRATION");
            if ("DIALOGUE".equalsIgnoreCase(type) && ai.get("isDialogue") != null
                    && "false".equalsIgnoreCase(ai.get("isDialogue").toString())) {
                type = "NARRATION";
            }
            seg.put("segmentType", type.toUpperCase(Locale.ROOT));
            String speakerGuess = firstNonBlank(
                    ai.get("speaker") == null ? null : ai.get("speaker").toString(),
                    ai.get("speakerId") == null ? null : ai.get("speakerId").toString(),
                    firstNonBlank(ai.get("speakerName") == null ? null : ai.get("speakerName").toString(), null),
                    "Narrator");
            String speakerId = firstNonBlank(
                    ai.get("speakerId") == null ? null : ai.get("speakerId").toString(),
                    slug(speakerGuess));
            seg.put("speakerId", speakerId);
            seg.put("speaker", speakerGuess);
            seg.put("narrativePerspective", firstNonBlank(
                    ai.get("narrativePerspective") == null ? null : ai.get("narrativePerspective").toString(),
                    deterministic.narrativePerspective()));
            String delivery = firstNonBlank(
                    ai.get("deliveryStyle") == null ? null : ai.get("deliveryStyle").toString(),
                    ai.get("emotion") == null ? null : ai.get("emotion").toString(),
                    "NEUTRAL").toUpperCase(Locale.ROOT);
            if ("WHISPER".equals(delivery)) delivery = "WHISPER";
            seg.put("deliveryStyle", delivery);
            double conf = 0.75;
            Object rawConf = ai.get("attributionConfidence") != null
                    ? ai.get("attributionConfidence") : ai.get("confidence");
            if (rawConf instanceof Number n) conf = Math.max(0.0, Math.min(1.0, n.doubleValue()));
            seg.put("attributionConfidence", conf);
            seg.put("sequenceNumber", seq++);
            seg.put("segmentId", "ch" + chapterIndex + "-s" + seq);
            seg.put("analysisStatus", "PROVISIONAL");
            aligned.add(seg);
            cursor = idx + text.length();
        }
        if (aligned.isEmpty()) return null;
        if (!sourceText.substring(cursor).strip().isEmpty()) return null;
        if (!stripWhitespace(joinTexts(aligned)).equals(stripWhitespace(sourceText))) return null;
        return aligned;
    }

    private static String joinTexts(List<Map<String, Object>> segments) {
        StringBuilder sb = new StringBuilder();
        for (Map<String, Object> seg : segments) {
            sb.append(seg.get("text"));
        }
        return sb.toString();
    }

    private record Line(int start, int end, String raw, String trimmed) {}
    private record Span(int start, String text) {}
    private record QuoteSpan(int openStart, int contentStart, int contentEnd, int closeEnd) {}

    private static List<Line> splitLines(String text) {
        List<Line> lines = new ArrayList<>();
        int start = 0;
        for (int i = 0; i <= text.length(); i++) {
            if (i == text.length() || text.charAt(i) == '\n') {
                int end = i > start && text.charAt(i - 1) == '\r' ? i - 1 : i;
                if (end < start) end = start;
                String raw = text.substring(start, Math.min(end, text.length()));
                lines.add(new Line(start, Math.min(end, text.length()), raw, raw.strip()));
                start = i + 1;
            }
        }
        return lines;
    }

    private static List<Span> splitSentences(String paragraph) {
        List<Span> result = new ArrayList<>();
        int start = 0;
        int i = 0;
        boolean inQuote = false;
        while (i < paragraph.length()) {
            char c = paragraph.charAt(i);
            if (c == '"' || c == '“' || c == '”') inQuote = !inQuote && (c == '"' || c == '“');
            boolean terminator = c == '.' || c == '!' || c == '?' || c == '…';
            if (terminator) {
                int end = i + 1;
                while (end < paragraph.length() && (paragraph.charAt(end) == '.' || paragraph.charAt(end) == '!'
                        || paragraph.charAt(end) == '?' || paragraph.charAt(end) == '…')) end++;
                while (end < paragraph.length() && (paragraph.charAt(end) == '"' || paragraph.charAt(end) == '”'
                        || paragraph.charAt(end) == '’' || paragraph.charAt(end) == '\'')) end++;
                boolean abbreviation = c == '.' && end < paragraph.length()
                        && Character.isLetter(paragraph.charAt(end))
                        && end - 1 > start
                        && Character.isUpperCase(paragraph.charAt(i > 0 ? i - 1 : 0)) == false;
                boolean nextStartsSentence = end >= paragraph.length()
                        || Character.isWhitespace(paragraph.charAt(end));
                if (!abbreviation && nextStartsSentence) {
                    String chunk = paragraph.substring(start, end).strip();
                    if (!chunk.isEmpty()) result.add(new Span(start, chunk));
                    start = end;
                    while (start < paragraph.length() && Character.isWhitespace(paragraph.charAt(start))) start++;
                    i = start;
                    continue;
                }
                i = end;
                continue;
            }
            i++;
        }
        if (start < paragraph.length()) {
            String tail = paragraph.substring(start).strip();
            if (!tail.isEmpty()) result.add(new Span(start, tail));
        }
        return result;
    }

    private static List<QuoteSpan> findQuotes(String sentence) {
        List<QuoteSpan> quotes = new ArrayList<>();
        int i = 0;
        while (i < sentence.length()) {
            char c = sentence.charAt(i);
            boolean open = c == '"' || c == '“';
            if (open) {
                char closeChar = c == '“' ? '”' : '"';
                int close = sentence.indexOf(closeChar, i + 1);
                if (close < 0 && c == '“') close = sentence.indexOf('"', i + 1);
                if (close < 0) close = sentence.indexOf('”', i + 1);
                if (close > i + 1) {
                    quotes.add(new QuoteSpan(i, i + 1, close, close + 1));
                    i = close + 1;
                    continue;
                }
            }
            i++;
        }
        return quotes;
    }

    private static String firstNonBlank(String... values) {
        for (String v : values) {
            if (v != null && !v.isBlank()) return v.trim();
        }
        return null;
    }
}
