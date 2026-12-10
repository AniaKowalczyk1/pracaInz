package pl.terenowagra.backend.profile.dto;

public record StatisticsData(
        long totalPoints,
        long totalDistanceMeters,
        long activitiesCount,
        long territoriesOwned
) {}