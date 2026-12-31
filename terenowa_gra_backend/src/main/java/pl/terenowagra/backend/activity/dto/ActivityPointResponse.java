package pl.terenowagra.backend.activity.dto;

import java.time.Instant;

public record ActivityPointResponse(
        double latitude,
        double longitude,
        Instant recordedAt,
        int sequenceNumber,
        Double accuracyMeters,
        int segmentNumber
) {}