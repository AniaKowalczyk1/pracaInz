package pl.terenowagra.backend.profile.dto;

public record RankingData(
        Integer overallPosition,
        Integer weeklyPosition,
        Integer friendsOverallPosition,
        Integer friendsWeeklyPosition
) {}