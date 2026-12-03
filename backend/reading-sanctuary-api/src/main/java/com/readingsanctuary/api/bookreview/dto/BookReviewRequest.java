package com.readingsanctuary.api.bookreview.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;

public record BookReviewRequest(
    @Min(1)
    @Max(5)
    Integer rating,

    String review,
    @Min(0) @Max(5) Integer spice,
    @Min(0) @Max(5) Integer fluff,
    @Min(0) @Max(5) Integer tear,
    @Min(0) @Max(5) Integer humor,
    Boolean readAgain
) {}
