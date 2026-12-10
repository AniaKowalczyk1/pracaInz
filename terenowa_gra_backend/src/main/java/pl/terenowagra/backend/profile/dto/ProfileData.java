package pl.terenowagra.backend.profile.dto;

public record ProfileData(
        Long id,
        String username,
        String avatarUrl
) {}