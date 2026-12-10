package pl.terenowagra.backend.profile.dto;

public record PublicProfileResponse(
        ProfileData profile,
        StatisticsData statistics,
        RankingData ranking
) {
}