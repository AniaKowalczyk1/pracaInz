package pl.terenowagra.backend.activity.dto;

import java.time.Instant;

public record ActivityListItemResponse(
        Long id,
        Instant startTime,
        Instant endTime,
        double distanceMeters,
        long durationSeconds,
        int points,
        String status,
        Double averagePaceSecondsPerKm
) {}