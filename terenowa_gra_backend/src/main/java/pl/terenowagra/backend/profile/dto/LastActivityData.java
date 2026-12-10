package pl.terenowagra.backend.profile.dto;

import java.time.Instant;

public record LastActivityData(
        Long id,
        Instant startTime,
        Long distanceMeters,
        Long durationSeconds,
        Long points
) {}