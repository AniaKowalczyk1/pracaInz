package pl.terenowagra.backend.activity.dto;

import java.time.Instant;
import java.util.List;

public record ActivityCellResponse(
        String cellId,
        int resolution,
        Instant capturedAt,
        List<List<Double>> vertices
) {}