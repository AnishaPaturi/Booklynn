package com.readingsanctuary.api.ai;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/ai-gateway")
public class AiGatewayController {

    private final AiGatewayService gateway;

    public AiGatewayController(AiGatewayService gateway) {
        this.gateway = gateway;
    }

    @GetMapping("/status")
    public Map<String, Object> status(@AuthenticationPrincipal Jwt jwt) {
        return gateway.statusForUser(UUID.fromString(jwt.getSubject()));
    }

    public record TranscriptRequest(String action, String transcript, String bookTitle, boolean consentGranted) {}

    @PostMapping("/voice/grammar-organize")
    public Map<String, Object> processTranscript(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody TranscriptRequest req) {
        return gateway.processTranscript(
                UUID.fromString(jwt.getSubject()),
                req.action(),
                req.transcript(),
                req.bookTitle(),
                req.consentGranted());
    }

    public record FigurineInstructionRequest(String instruction, String characterName, String bookTitle, Integer tierCount, boolean consentGranted, Map<String, Object> currentState) {}

    @PostMapping("/figurines/parse-instruction")
    public Map<String, Object> parseFigurine(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody FigurineInstructionRequest req) {
        return gateway.parseFigurineInstruction(
                UUID.fromString(jwt.getSubject()),
                req.instruction(),
                req.characterName(),
                req.bookTitle(),
                req.tierCount() != null ? req.tierCount() : 3,
                req.consentGranted(), req.currentState());
    }

    public record FigurinePhotoRequest(String imageBase64, String mimeType, boolean consentGranted) {}

    @PostMapping("/figurines/analyze-photo")
    public Map<String, Object> analyzeFigurinePhoto(@AuthenticationPrincipal Jwt jwt, @RequestBody FigurinePhotoRequest req) {
        return gateway.analyzeFigurinePhoto(UUID.fromString(jwt.getSubject()), req.imageBase64(), req.mimeType(), req.consentGranted());
    }

    public record MultiVoiceAnalyzeRequest(UUID bookId, String bookTitle, String chapterText, boolean consentGranted) {}

    @PostMapping("/multivoice/analyze-chapter")
    public Map<String, Object> analyzeChapter(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody MultiVoiceAnalyzeRequest req) {
        return gateway.analyzeChapterForMultiVoice(
                UUID.fromString(jwt.getSubject()),
                req.bookId(),
                req.bookTitle(),
                req.chapterText(),
                req.consentGranted());
    }

    public record SeriesIdentifyRequest(String title, String author, String isbn, Boolean persist) {}

    @PostMapping("/series/identify")
    public Map<String, Object> identifySeries(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody SeriesIdentifyRequest req) {
        return gateway.identifySeries(
                UUID.fromString(jwt.getSubject()),
                req.title(),
                req.author(),
                req.isbn(),
                Boolean.TRUE.equals(req.persist()));
    }

    public record DiscoverRecommendRequest(
            String query,
            String mode,
            Boolean spoilerFree,
            Boolean includeNovellas,
            String seriesPreference,
            List<String> ownedTitles) {}

    @PostMapping("/discover/recommend")
    public Map<String, Object> recommendBooks(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody DiscoverRecommendRequest req) {
        return gateway.recommendBooks(
                UUID.fromString(jwt.getSubject()),
                req.query(),
                req.mode(),
                req.spoilerFree() == null || req.spoilerFree(),
                req.includeNovellas() == null || req.includeNovellas(),
                req.seriesPreference(),
                req.ownedTitles());
    }

    @GetMapping("/elevenlabs/voices")
    public Map<String, Object> elevenLabsVoices() {
        List<Map<String, Object>> voices = gateway.listElevenLabsVoices();
        return Map.of("configured", gateway.isElevenLabsConfigured(), "voices", voices);
    }

    public record SynthesizeRequest(
            String bookId,
            Integer chapterIndex,
            Integer segmentIndex,
            String characterName,
            String emotion,
            String voiceId,
            String text,
            boolean approvedCost,
            String documentKey,
            String narrationSegmentId,
            String deliveryStyle) {}

    @PostMapping("/elevenlabs/synthesize")
    public Map<String, Object> synthesize(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody SynthesizeRequest req) {
        UUID bookUuid = null;
        if (req.bookId() != null) {
            try {
                bookUuid = UUID.fromString(req.bookId().trim());
            } catch (IllegalArgumentException ignored) {
                // Local device books use non-UUID identifiers and are cached on-device.
            }
        }
        String emotion = req.deliveryStyle() != null && !req.deliveryStyle().isBlank()
                ? req.deliveryStyle() : req.emotion();
        return gateway.synthesizeElevenLabs(
                UUID.fromString(jwt.getSubject()),
                bookUuid,
                req.chapterIndex() != null ? req.chapterIndex() : 0,
                req.segmentIndex() != null ? req.segmentIndex() : 0,
                req.characterName(),
                emotion,
                req.voiceId(),
                req.text(),
                req.approvedCost());
    }
}
