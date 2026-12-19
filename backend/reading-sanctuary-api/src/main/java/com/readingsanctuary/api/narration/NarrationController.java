package com.readingsanctuary.api.narration;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

/**
 * Integrated narration engine API. All data is scoped to the authenticated
 * account; no provider keys are exposed to the client.
 */
@RestController
@RequestMapping("/api/v1/narration")
public class NarrationController {

    private final NarrationAnalysisService narration;

    public NarrationController(NarrationAnalysisService narration) {
        this.narration = narration;
    }

    private static UUID user(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }

    @PostMapping("/documents/analyze")
    public Map<String, Object> analyzeDocument(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.analyzeDocument(user(jwt), req);
    }

    @PostMapping("/chunks/analyze")
    public Map<String, Object> analyzeChunk(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.analyzeChunk(user(jwt), req);
    }

    @GetMapping("/documents/state")
    public Map<String, Object> documentState(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String bookId,
            @RequestParam String fileId) {
        return narration.documentState(user(jwt), bookId, fileId);
    }

    @GetMapping("/cast")
    public Map<String, Object> cast(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String documentId) {
        return Map.of("cast", narration.listCast(user(jwt), documentId));
    }

    @PostMapping("/cast")
    public Map<String, Object> saveCast(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.saveCast(user(jwt), req);
    }

    @PostMapping("/cast/merge")
    public Map<String, Object> mergeCast(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.mergeCast(user(jwt), req);
    }

    @PostMapping("/segments/speaker")
    public Map<String, Object> updateSegmentSpeaker(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.updateSegmentSpeaker(user(jwt), req);
    }

    @GetMapping("/preferences")
    public Map<String, Object> preferences(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String bookId,
            @RequestParam String fileId) {
        return narration.getPreferences(user(jwt), bookId, fileId);
    }

    @PutMapping("/preferences")
    public Map<String, Object> savePreferences(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.savePreferences(user(jwt), req);
    }

    @GetMapping("/pronunciations")
    public Map<String, Object> pronunciations(@AuthenticationPrincipal Jwt jwt) {
        return Map.of("pronunciations", narration.listPronunciations(user(jwt)));
    }

    @PostMapping("/pronunciations")
    public Map<String, Object> savePronunciation(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.savePronunciation(user(jwt), req);
    }

    @DeleteMapping("/pronunciations")
    public Map<String, Object> deletePronunciation(
            @AuthenticationPrincipal Jwt jwt,
            @RequestParam String pattern) {
        return narration.deletePronunciation(user(jwt), pattern);
    }

    @PostMapping("/offline-manifest")
    public Map<String, Object> saveOfflineManifest(
            @AuthenticationPrincipal Jwt jwt,
            @RequestBody Map<String, Object> req) {
        return narration.saveOfflineManifest(user(jwt), req);
    }
}
