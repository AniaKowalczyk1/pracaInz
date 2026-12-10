package pl.terenowagra.backend.activity.dto;

import java.util.List;

public record FriendActivityPageResponse(
        List<FriendActivityListItemResponse> items,
        int page,
        int size,
        long totalElements,
        boolean hasNext
) {}