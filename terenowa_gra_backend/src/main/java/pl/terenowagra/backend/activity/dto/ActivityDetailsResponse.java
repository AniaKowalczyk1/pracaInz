package pl.terenowagra.backend.activity.dto;

import java.time.Instant;
import java.util.List;

public record ActivityDetailsResponse(
        Long id,
        Instant startTime,
        Instant endTime,
        double distanceMeters,
        long durationSeconds,
        int points,
        String status,
        Double averagePaceSecondsPerKm,
        List<ActivityPointResponse> route,
        List<ActivityCellResponse> capturedCells
) {}