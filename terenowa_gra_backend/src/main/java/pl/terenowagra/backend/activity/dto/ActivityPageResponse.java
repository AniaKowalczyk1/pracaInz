package pl.terenowagra.backend.activity.dto;

import java.util.List;

public record ActivityPageResponse(
        List<ActivityListItemResponse> items,
        int page,
        int size,
        long totalElements,
        boolean hasNext
) {}