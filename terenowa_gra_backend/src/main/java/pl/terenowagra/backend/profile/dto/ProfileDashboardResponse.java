package pl.terenowagra.backend.profile.dto;

public record ProfileDashboardResponse(
        ProfileData profile,
        StatisticsData statistics,
        RankingData ranking,
        LastActivityData lastActivity
) {}