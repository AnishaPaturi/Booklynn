package com.readingsanctuary.api.narration;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.Test;

class NarrationEngineTest {

    @Test
    void normalizesScientificNotationForSpeechOnly() {
        assertEquals("H two O", NarrationTextNormalizer.normalize("H₂O", List.of()));
        assertEquals("C O two", NarrationTextNormalizer.normalize("CO₂", List.of()));
        assertEquals("sodium chloride", NarrationTextNormalizer.normalize("NaCl", List.of()));
        assertEquals("H two S O four", NarrationTextNormalizer.normalize("H₂SO₄", List.of()));
        assertEquals("delta H", NarrationTextNormalizer.normalize("ΔH", List.of()));
        assertEquals("twenty-five degrees Celsius",
                NarrationTextNormalizer.normalize("25°C", List.of()));
        assertTrue(NarrationTextNormalizer.normalize("10⁻³", List.of())
                .contains("ten to the power of minus three"));
        assertEquals("sodium chloride", NarrationTextNormalizer.normalize("NaCl", List.of()));
        assertEquals("salt", NarrationTextNormalizer.normalize("NaCl",
                List.of(Map.of("pattern", "NaCl", "replacement", "salt", "matchCase", "true"))));
    }

    @Test
    void chemistryConversationGetsTwoConsistentSpeakers() {
        String text = """
                Teacher: Why do atoms form chemical bonds?
                Student: To achieve a more stable electronic configuration.
                Teacher: Correct. Now let us discuss ionic bonding.
                """;
        var result = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "chem-doc", 1, "chapter-1", 1, null, text, "", List.of()));
        assertEquals("CONVERSATION", result.documentType());
        assertEquals(3, result.segments().size());
        assertEquals("teacher", result.segments().get(0).get("speakerId"));
        assertEquals("QUESTION", result.segments().get(0).get("segmentType"));
        assertEquals("Why do atoms form chemical bonds?",
                result.segments().get(0).get("speechText"));
        assertEquals("student", result.segments().get(1).get("speakerId"));
        assertEquals("ANSWER", result.segments().get(1).get("segmentType"));
        assertEquals("teacher", result.segments().get(2).get("speakerId"));
        assertTrue(NarrationSegmenter.validateAlignment(text, result.segments()));
        // Ordinary prose must not be converted into an invented conversation.
        var prose = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "chem-doc", 1, "chapter-1", 1, null,
                "Atoms form bonds to achieve a stable electron configuration.", "", List.of()));
        assertFalse(prose.segments().stream()
                .anyMatch(s -> "teacher".equals(s.get("speakerId")) || "student".equals(s.get("speakerId"))));
    }

    @Test
    void dualPovNovelSwitchesNarratorVoiceByChapter() {
        String taraText = "Chapter 1 — Tara\n\nI woke up early and looked outside the window.";
        String johnText = "Chapter 2 — John\n\nI had barely slept the previous night.";
        var tara = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "pov-doc", 1, "chapter-1", 1, null, taraText, "", List.of()));
        var john = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "pov-doc", 2, "chapter-2", 2, null, johnText, "", List.of()));
        assertEquals("FIRST_PERSON", tara.narrativePerspective());
        assertEquals("tara", tara.segments().get(tara.segments().size() - 1).get("speakerId"));
        assertEquals("FEMALE", tara.segments().get(tara.segments().size() - 1).get("speakerGender"));
        assertEquals("john", john.segments().get(john.segments().size() - 1).get("speakerId"));
        assertEquals("MALE", john.segments().get(john.segments().size() - 1).get("speakerGender"));
        assertTrue(NarrationSegmenter.validateAlignment(taraText, tara.segments()));
        assertTrue(NarrationSegmenter.validateAlignment(johnText, john.segments()));
    }

    @Test
    void thirdPersonNovelUsesNarratorAndCharacterVoices() {
        String text = "Tara woke up early in the morning.\n"
                + "\"I need to leave soon,\" Tara said.\n"
                + "John looked at her.\n"
                + "\"Wait for me,\" John replied.";
        var result = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "novel-doc", 1, "chapter-1", 1, null, text, "", List.of()));
        assertEquals("THIRD_PERSON", result.narrativePerspective());
        var dialogueSpeakers = new ArrayList<String>();
        for (var seg : result.segments()) {
            if ("DIALOGUE".equals(seg.get("segmentType"))) {
                dialogueSpeakers.add(String.valueOf(seg.get("speakerId")));
            }
        }
        assertEquals(List.of("tara", "john"), dialogueSpeakers);
        // Narration stays in the narrator voice.
        long narratorSegments = result.segments().stream()
                .filter(s -> "NARRATION".equals(s.get("segmentType")))
                .filter(s -> "narrator".equals(s.get("speakerId")))
                .count();
        assertTrue(narratorSegments >= 4, "Expected narrator lines, got " + narratorSegments);
        var tara = result.characters().stream()
                .filter(c -> "tara".equals(c.get("speakerId"))).findFirst().orElseThrow();
        var john = result.characters().stream()
                .filter(c -> "john".equals(c.get("speakerId"))).findFirst().orElseThrow();
        assertEquals("FEMALE", tara.get("gender"));
        assertEquals("MALE", john.get("gender"));
        assertTrue(NarrationSegmenter.validateAlignment(text, result.segments()));
    }

    @Test
    void rejectsAiRewriteAndAcceptsExactSegments() {
        String source = "Tara woke up early. \"Wait for me,\" John replied.";
        var deterministic = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "doc", 1, "chapter-1", 1, null, source, "", List.of()));
        List<Map<String, Object>> rewritten = List.of(
                Map.of("text", "Tara woke up early.", "speaker", "Narrator",
                        "segmentType", "NARRATION", "deliveryStyle", "NEUTRAL"),
                Map.of("text", "John asked her to wait.", "speaker", "John",
                        "segmentType", "DIALOGUE", "deliveryStyle", "NEUTRAL"));
        assertNull(NarrationSegmenter.alignAiSegments(source, rewritten, deterministic,
                "doc", 1, "chapter-1", 1, null));

        List<Map<String, Object>> exact = List.of(
                Map.of("text", "Tara woke up early.", "speaker", "Narrator",
                        "segmentType", "NARRATION", "deliveryStyle", "NEUTRAL"),
                Map.of("text", "\"Wait for me,\"", "speaker", "John",
                        "segmentType", "DIALOGUE", "deliveryStyle", "NEUTRAL"),
                Map.of("text", "John replied.", "speaker", "Narrator",
                        "segmentType", "NARRATION", "deliveryStyle", "NEUTRAL"));
        var aligned = NarrationSegmenter.alignAiSegments(source, exact, deterministic,
                "doc", 1, "chapter-1", 1, null);
        assertNotNull(aligned);
        assertEquals(3, aligned.size());
        assertEquals(0, aligned.get(0).get("startOffset"));
        assertEquals("dialogue", String.valueOf(aligned.get(1).get("segmentType")).toLowerCase());
        assertTrue(NarrationSegmenter.validateAlignment(source, aligned));
    }

    @Test
    void validatesCoverageAndDetectsDroppedText() {
        String source = "One sentence here. Another sentence there.";
        var result = NarrationSegmenter.segment(new NarrationSegmenter.ChapterInput(
                "doc", 1, "chapter-1", 1, null, source, "", List.of()));
        assertTrue(NarrationSegmenter.validateAlignment(source, result.segments()));
        List<Map<String, Object>> dropped = new ArrayList<>(result.segments());
        dropped.remove(dropped.size() - 1);
        assertFalse(NarrationSegmenter.validateAlignment(source, dropped));
    }
}
