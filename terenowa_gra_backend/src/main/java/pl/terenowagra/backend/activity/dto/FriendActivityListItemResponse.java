package pl.terenowagra.backend.activity.dto;

import java.time.Instant;

public record FriendActivityListItemResponse(
        Long id,
        Long userId,
        String username,
        String avatarUrl,
        Instant startTime,
        Instant endTime,
        double distanceMeters,
        long durationSeconds,
        int points,
        String status,
        Double averagePaceSecondsPerKm
) {}