
package pl.terenowagra.backend.activity;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import pl.terenowagra.backend.activity.dto.ActivityCellResponse;
import pl.terenowagra.backend.activity.dto.ActivityDetailsResponse;
import pl.terenowagra.backend.activity.dto.ActivityListItemResponse;
import pl.terenowagra.backend.activity.dto.ActivityPageResponse;
import pl.terenowagra.backend.activity.dto.ActivityPointResponse;
import pl.terenowagra.backend.activity.dto.FriendActivityListItemResponse;
import pl.terenowagra.backend.activity.dto.FriendActivityPageResponse;
import pl.terenowagra.backend.territory.H3Service;

import java.util.List;

@Service
public class ActivityHistoryService {

    private static final int H3_RESOLUTION = 10;

    private final ActivityHistoryRepository repository;
    private final H3Service h3Service;

    public ActivityHistoryService(
            ActivityHistoryRepository repository,
            H3Service h3Service
    ) {
        this.repository = repository;
        this.h3Service = h3Service;
    }

    // Lista aktywności z paginacją.
    @Transactional(readOnly = true)
    public ActivityPageResponse pobierzListe(
            Long userId,
            int page,
            int size
    ) {
        if (page < 0) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Numer strony nie może być ujemny"
            );
        }

        if (size < 1 || size > 100) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Rozmiar strony musi wynosić od 1 do 100"
            );
        }

        long offset = (long) page * size;

        List<ActivityHistoryRepository.ActivityRow> rows =
                repository.pobierzListe(userId, size, offset);

        long totalElements = repository.policzAktywnosci(userId);

        List<ActivityListItemResponse> items = rows.stream()
                .map(this::toListItem)
                .toList();

        boolean hasNext = offset + rows.size() < totalElements;

        return new ActivityPageResponse(
                items,
                page,
                size,
                totalElements,
                hasNext
        );
    }

    // Szczegóły aktywności wraz z trasą GPS i zdobytymi komórkami.
    @Transactional(readOnly = true)
    public ActivityDetailsResponse pobierzSzczegoly(
            Long activityId,
            Long userId
    ) {
        ActivityHistoryRepository.ActivityRow activity =
                repository.pobierzAktywnosc(activityId, userId);

        if (activity == null) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywności"
            );
        }

        List<ActivityPointResponse> route =
                repository.pobierzPunktyTrasy(activityId);

        List<ActivityHistoryRepository.CellHistoryRow> cellRows =
                repository.pobierzKomorkiZHistorii(activityId, userId);

        List<ActivityCellResponse> capturedCells = cellRows.stream()
                .map(cell -> new ActivityCellResponse(
                        cell.cellId(),
                        H3_RESOLUTION,
                        cell.capturedAt(),
                        h3Service.pobierzGranicePola(cell.cellId())
                ))
                .toList();

        return new ActivityDetailsResponse(
                activity.id(),
                activity.startTime(),
                activity.endTime(),
                activity.distanceMeters(),
                activity.durationSeconds(),
                activity.points(),
                activity.status(),
                obliczTempo(
                        activity.distanceMeters(),
                        activity.durationSeconds()
                ),
                route,
                capturedCells
        );
    }

    private ActivityListItemResponse toListItem(
            ActivityHistoryRepository.ActivityRow activity
    ) {
        return new ActivityListItemResponse(
                activity.id(),
                activity.startTime(),
                activity.endTime(),
                activity.distanceMeters(),
                activity.durationSeconds(),
                activity.points(),
                activity.status(),
                obliczTempo(
                        activity.distanceMeters(),
                        activity.durationSeconds()
                )
        );
    }

    // Tempo w sekundach na kilometr.
    private Double obliczTempo(
            double distanceMeters,
            long durationSeconds
    ) {
        if (distanceMeters <= 0 || durationSeconds <= 0) {
            return null;
        }

        return durationSeconds / (distanceMeters / 1000.0);
    }




    @Transactional(readOnly = true)
    public FriendActivityPageResponse pobierzListeZnajomych(
            Long currentUserId,
            int page,
            int size
    ) {
        if (page < 0) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Numer strony nie może być ujemny"
            );
        }

        if (size < 1 || size > 100) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Rozmiar strony musi wynosić od 1 do 100"
            );
        }

        long offset = (long) page * size;

        List<ActivityHistoryRepository.FriendActivityRow> rows =
                repository.pobierzListeZnajomych(currentUserId, size, offset);

        long totalElements =
                repository.policzAktywnosciZnajomych(currentUserId);

        List<FriendActivityListItemResponse> items = rows.stream()
                .map(row -> new FriendActivityListItemResponse(
                        row.id(),
                        row.userId(),
                        row.username(),
                        row.avatarUrl(),
                        row.startTime(),
                        row.endTime(),
                        row.distanceMeters(),
                        row.durationSeconds(),
                        row.points(),
                        row.status(),
                        obliczTempo(
                                row.distanceMeters(),
                                row.durationSeconds()
                        )
                ))
                .toList();

        boolean hasNext = offset + items.size() < totalElements;

        return new FriendActivityPageResponse(
                items,
                page,
                size,
                totalElements,
                hasNext
        );
    }

    // Historia aktywności konkretnego znajomego z paginacją.
    @Transactional(readOnly = true)
    public ActivityPageResponse pobierzListeZnajomego(
            Long userId,
            int page,
            int size
    ) {
        if (page < 0) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Numer strony nie może być ujemny"
            );
        }

        if (size < 1 || size > 100) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Rozmiar strony musi wynosić od 1 do 100"
            );
        }

        long offset = (long) page * size;

        List<ActivityHistoryRepository.ActivityRow> rows =
                repository.pobierzListeZnajomego(
                        userId,
                        size,
                        offset
                );

        long totalElements =
                repository.policzAktywnosciZnajomego(userId);

        List<ActivityListItemResponse> items = rows.stream()
                .map(this::toListItem)
                .toList();

        boolean hasNext = offset + items.size() < totalElements;

        return new ActivityPageResponse(
                items,
                page,
                size,
                totalElements,
                hasNext
        );
    }
}
