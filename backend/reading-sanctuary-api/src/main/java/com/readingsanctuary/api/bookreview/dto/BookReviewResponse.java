package com.readingsanctuary.api.bookreview.dto;

import java.time.OffsetDateTime;
import java.util.UUID;

public record BookReviewResponse(
    UUID id,
    UUID bookId,
    Integer rating,
    String review,
    Integer spice,
    Integer fluff,
    Integer tear,
    Integer humor,
    Boolean readAgain,
    OffsetDateTime createdAt,
    OffsetDateTime updatedAt
) {}
