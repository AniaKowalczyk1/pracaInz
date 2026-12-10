package pl.terenowagra.backend.activity;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.Authentication;
import org.springframework.web.server.ResponseStatusException;

import pl.terenowagra.backend.activity.dto.ActivityPageResponse;
import pl.terenowagra.backend.activity.dto.FriendActivityPageResponse;
import pl.terenowagra.backend.activity.dto.ActivityDetailsResponse;
import pl.terenowagra.backend.friends.FriendshipRepository;
import pl.terenowagra.backend.auth.User;
import pl.terenowagra.backend.auth.UserRepository;

@RestController
@RequestMapping("/api/friends/activities")
public class FriendActivityController {

    private final FriendshipRepository friendshipRepository;
    private final ActivityHistoryRepository activityHistoryRepository;
    private final ActivityHistoryService activityHistoryService;
    private final UserRepository userRepository;

    public FriendActivityController(
            FriendshipRepository friendshipRepository,
            ActivityHistoryRepository activityHistoryRepository,
            ActivityHistoryService activityHistoryService,
            UserRepository userRepository
    ) {
        this.friendshipRepository = friendshipRepository;
        this.activityHistoryRepository = activityHistoryRepository;
        this.activityHistoryService = activityHistoryService;
        this.userRepository = userRepository;
    }

    // Lista aktywności zaakceptowanych znajomych
    @GetMapping
    public FriendActivityPageResponse getFriendActivities(
            Authentication authentication,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        return activityHistoryService.pobierzListeZnajomych(
                currentUserId,
                page,
                size
        );
    }

    // Szczegóły aktywności znajomego
    @GetMapping("/{activityId}")
    public ActivityDetailsResponse getFriendActivityDetails(
            @PathVariable Long activityId,
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        // Najpierw ustalamy właściciela aktywności
        Long ownerId = activityHistoryRepository
                .pobierzWlascicielaAktywnosci(activityId);

        if (ownerId == null) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywności"
            );
        }

        // Użytkownik nie może oglądać aktywności osoby,
        // która nie jest jego zaakceptowanym znajomym
        boolean areFriends = friendshipRepository
                .findAcceptedFriendshipBetween(currentUserId, ownerId)
                .isPresent();

        if (!areFriends) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND,
                    "Nie znaleziono aktywności"
            );
        }

        // Przekazujemy ID właściciela, a nie zalogowanego użytkownika.
        // Istniejąca metoda sprawdza właściciela aktywności.
        return activityHistoryService.pobierzSzczegoly(
                activityId,
                ownerId
        );
    }

    private Long getCurrentUserId(Authentication authentication) {
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {

            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Użytkownik nie jest zalogowany"
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowe ID użytkownika"
            );
        }
    }

    // Historia aktywności konkretnego znajomego
    @GetMapping("/user/{userId}")
    public ActivityPageResponse getFriendActivityHistory(
            @PathVariable Long userId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        userRepository.findById(userId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza"
                ));

        friendshipRepository.findAcceptedFriendshipBetween(
                currentUserId,
                userId
        ).orElseThrow(() -> new ResponseStatusException(
                HttpStatus.FORBIDDEN,
                "Historia aktywności jest dostępna tylko dla znajomych"
        ));

        return activityHistoryService.pobierzListeZnajomego(
                userId,
                page,
                size
        );
    }
}