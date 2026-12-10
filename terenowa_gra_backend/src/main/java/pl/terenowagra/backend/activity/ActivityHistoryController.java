
package pl.terenowagra.backend.activity;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import pl.terenowagra.backend.activity.dto.ActivityDetailsResponse;
import pl.terenowagra.backend.activity.dto.ActivityPageResponse;

@RestController
@RequestMapping("/api/activity-history")
public class ActivityHistoryController {

    private final ActivityHistoryService activityHistoryService;

    public ActivityHistoryController(
            ActivityHistoryService activityHistoryService
    ) {
        this.activityHistoryService = activityHistoryService;
    }

    private Long getAuthenticatedUserId(Authentication authentication) {
        if (authentication == null || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować, aby wykonać tę operację."
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nie udało się odczytać użytkownika z tokenu."
            );
        }
    }

    // GET /api/activity-history?page=0&size=20
    @GetMapping
    public ActivityPageResponse getAll(
            Authentication authentication,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size
    ) {
        Long userId = getAuthenticatedUserId(authentication);

        return activityHistoryService.pobierzListe(
                userId,
                page,
                size
        );
    }

    // GET /api/activity-history/{id}
    @GetMapping("/{id}")
    public ActivityDetailsResponse getById(
            @PathVariable Long id,
            Authentication authentication
    ) {
        Long userId = getAuthenticatedUserId(authentication);

        return activityHistoryService.pobierzSzczegoly(
                id,
                userId
        );
    }
}
