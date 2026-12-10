
package pl.terenowagra.backend.friends;

import pl.terenowagra.backend.auth.User;
import pl.terenowagra.backend.auth.UserRepository;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import pl.terenowagra.backend.profile.ProfileDashboardService;
import pl.terenowagra.backend.profile.dto.FriendProfileResponse;
import pl.terenowagra.backend.profile.dto.PublicProfileResponse;

import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.HashMap;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/users")
public class UserSearchController {

    private final UserRepository userRepository;
    private final FriendshipRepository friendshipRepository;
    private final ProfileDashboardService profileDashboardService;

    public UserSearchController(
            UserRepository userRepository,
            FriendshipRepository friendshipRepository, ProfileDashboardService profileDashboardService
    ) {
        this.userRepository = userRepository;
        this.friendshipRepository = friendshipRepository;
        this.profileDashboardService = profileDashboardService;
    }

    @GetMapping("/search")
    public Page<UserSearchResponse> searchUsers(
            @RequestParam String query,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            Authentication authentication
    ) {
        // Sprawdzenie uwierzytelnienia.
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Wymagane logowanie"
            );
        }

        // W Twoim projekcie zakładamy, że JWT przekazuje ID użytkownika
        // jako authentication.getName().
        Long currentUserId;

        try {
            currentUserId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowa tożsamość użytkownika"
            );
        }

        // Upewniamy się, że konto istnieje i jest aktywne.
        User currentUser = userRepository.findById(currentUserId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Konto nie istnieje lub jest nieaktywne"
                ));

        String fragment = query.trim();

        if (fragment.length() < 2 || fragment.length() > 50) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Fraza musi mieć od 2 do 50 znaków"
            );
        }

        if (page < 0 || size < 1 || size > 50) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Nieprawidłowe parametry paginacji"
            );
        }

        Pageable pageable = PageRequest.of(
                page,
                size,
                Sort.by(Sort.Direction.ASC, "username")
        );

        // Pobieramy jedną stronę pasujących użytkowników.
        Page<User> usersPage = userRepository.searchActiveUsers(
                currentUser.getId(),
                fragment,
                pageable
        );

        List<User> users = usersPage.getContent();

        // Jeśli nie ma wyników, nie wykonujemy zapytania IN ().
        if (users.isEmpty()) {
            return new PageImpl<>(
                    List.of(),
                    usersPage.getPageable(),
                    usersPage.getTotalElements()
            );
        }

        Set<Long> otherIds = users.stream()
                .map(User::getId)
                .collect(Collectors.toSet());

        // Jedno zapytanie o relacje dla całej strony wyników.
        List<Friendship> relations =
                friendshipRepository.findActiveRelations(
                        currentUser.getId(),
                        otherIds
                );

        Map<Long, String> statusByUserId = new HashMap<>();

        for (Friendship friendship : relations) {

            Long otherUserId;

            if (friendship.getRequesterId().equals(currentUser.getId())) {
                otherUserId = friendship.getAddresseeId();
            } else {
                otherUserId = friendship.getRequesterId();
            }

            String status;

            if ("ACCEPTED".equals(friendship.getStatus())) {
                status = "ACCEPTED";
            } else if ("PENDING".equals(friendship.getStatus())) {

                if (friendship.getRequesterId()
                        .equals(currentUser.getId())) {
                    status = "PENDING_SENT";
                } else {
                    status = "PENDING_RECEIVED";
                }

            } else {
                continue;
            }

            statusByUserId.put(otherUserId, status);
        }

        // Nie zwracamy całej encji User ani danych wrażliwych.
        List<UserSearchResponse> response = users.stream()
                .map(user -> new UserSearchResponse(
                        user.getId(),
                        user.getUsername(),
                        user.getAvatarUrl(),
                        statusByUserId.getOrDefault(
                                user.getId(),
                                "NONE"
                        )
                ))
                .toList();

        return new PageImpl<>(
                response,
                usersPage.getPageable(),
                usersPage.getTotalElements()
        );
    }


    @GetMapping("/{userId}")
    public UserSearchResponse getUserById(
            @PathVariable Long userId,
            Authentication authentication
    ) {
        Long currentUserId = Long.parseLong(authentication.getName());

        User currentUser = userRepository.findById(currentUserId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Nie znaleziono aktywnego użytkownika"
                ));

        User user = userRepository.findById(userId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza"
                ));

        if (user.getId().equals(currentUser.getId())) {
            return new UserSearchResponse(
                    user.getId(),
                    user.getUsername(),
                    user.getAvatarUrl(),
                    "SELF"
            );
        }

        List<Friendship> relations =
                friendshipRepository.findActiveRelations(
                        currentUserId,
                        List.of(userId)
                );

        String friendshipStatus = relations.stream()
                .map(Friendship::getStatus)
                .findFirst()
                .map(status -> {
                    if (status.equals("ACCEPTED")) {
                        return "ACCEPTED";
                    }

                    Friendship relation = relations.get(0);

                    return relation.getRequesterId().equals(currentUserId)
                            ? "PENDING_SENT"
                            : "PENDING_RECEIVED";
                })
                .orElse("NONE");

        return new UserSearchResponse(
                user.getId(),
                user.getUsername(),
                user.getAvatarUrl(),
                friendshipStatus
        );
    }

    @GetMapping("/{userId}/profile")
    public PublicProfileResponse getPublicProfile(
            @PathVariable Long userId,
            Authentication authentication
    ) {
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Wymagane logowanie"
            );
        }

        Long currentUserId;

        try {
            currentUserId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowa tożsamość użytkownika"
            );
        }

        userRepository.findById(currentUserId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Konto nie istnieje lub jest nieaktywne"
                ));

        userRepository.findById(userId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza"
                ));

        var dashboard = profileDashboardService.getDashboard(userId);

        return new PublicProfileResponse(
                dashboard.profile(),
                dashboard.statistics(),
                dashboard.ranking()
        );
    }

    @GetMapping("/{userId}/friend-profile")
    public FriendProfileResponse getFriendProfile(
            @PathVariable Long userId,
            Authentication authentication
    ) {
        // Sprawdzenie logowania
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Wymagane logowanie"
            );
        }

        Long currentUserId;

        try {
            currentUserId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowa tożsamość użytkownika"
            );
        }

        // Sprawdzenie, czy zalogowany użytkownik jest aktywny
        userRepository.findById(currentUserId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Konto nie istnieje lub jest nieaktywne"
                ));

        // Sprawdzenie, czy profil należy do aktywnego użytkownika
        userRepository.findById(userId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza"
                ));

        // Sprawdzenie zaakceptowanej relacji znajomości
        friendshipRepository.findAcceptedFriendshipBetween(
                currentUserId,
                userId
        ).orElseThrow(() -> new ResponseStatusException(
                HttpStatus.FORBIDDEN,
                "Ostatnia aktywność jest dostępna tylko dla znajomych"
        ));

        // Pobranie danych profilu
        var dashboard = profileDashboardService.getDashboard(userId);

        return new FriendProfileResponse(
                dashboard.profile(),
                dashboard.statistics(),
                dashboard.ranking(),
                dashboard.lastActivity()
        );
    }

}
