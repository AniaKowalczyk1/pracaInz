package pl.terenowagra.backend.ranking.dto;

public record RankingEntry(
        int position,
        Long userId,
        String username,
        String avatarUrl,
        long points
) {}