
package pl.terenowagra.backend.friends;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import pl.terenowagra.backend.auth.User;
import pl.terenowagra.backend.auth.UserRepository;
import pl.terenowagra.backend.friends.dto.FriendRequestDto;
import pl.terenowagra.backend.friends.dto.FriendshipResponseDto;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/friends")
public class FriendRequestController {

    private final FriendshipRepository friendshipRepository;
    private final UserRepository userRepository;

    public FriendRequestController(
            FriendshipRepository friendshipRepository,
            UserRepository userRepository
    ) {
        this.friendshipRepository = friendshipRepository;
        this.userRepository = userRepository;
    }

    @PostMapping("/request")
    public ResponseEntity<?> sendRequest(
            @jakarta.validation.Valid @RequestBody FriendRequestDto request,
            Authentication authentication
    ){
        // JWT w Twojej aplikacji przechowuje ID użytkownika
        Long requesterId;

        try {
            requesterId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowa tożsamość użytkownika"
            );
        }

        Long addresseeId = request.addresseeId();

        if (requesterId.equals(addresseeId)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Nie możesz wysłać zaproszenia do siebie"
            );
        }

        User requester = userRepository.findById(requesterId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Konto nadawcy nie istnieje lub jest nieaktywne"
                ));

        User addressee = userRepository.findById(addresseeId)
                .filter(User::isActive)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono aktywnego użytkownika"
                ));

        // Nie pozwalamy na ponowne zaproszenie,
        // jeśli istnieje już aktywna relacja w dowolnym kierunku.
        boolean relationExists =
                friendshipRepository.existsByRequesterIdAndAddresseeIdAndStatus(
                        requester.getId(), addressee.getId(), "PENDING"
                )
                        || friendshipRepository.existsByRequesterIdAndAddresseeIdAndStatus(
                        addressee.getId(), requester.getId(), "PENDING"
                )
                        || friendshipRepository.existsByRequesterIdAndAddresseeIdAndStatus(
                        requester.getId(), addressee.getId(), "ACCEPTED"
                )
                        || friendshipRepository.existsByRequesterIdAndAddresseeIdAndStatus(
                        addressee.getId(), requester.getId(), "ACCEPTED"
                );

        if (relationExists) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Zaproszenie lub znajomość już istnieje"
            );
        }

        Friendship friendship = new Friendship();
        friendship.setRequesterId(requester.getId());
        friendship.setAddresseeId(addressee.getId());
        friendship.setStatus("PENDING");

        Friendship saved = friendshipRepository.save(friendship);

        return ResponseEntity.status(HttpStatus.CREATED).body(
                Map.of(
                        "id", saved.getId(),
                        "requesterId", saved.getRequesterId(),
                        "addresseeId", saved.getAddresseeId(),
                        "status", saved.getStatus(),
                        "createdAt", saved.getCreatedAt().toString()
                )
        );
    }


    @GetMapping("/requests/received")
    public List<Map<String, Object>> getReceivedRequests(
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        List<Friendship> requests =
                friendshipRepository.findByAddresseeIdAndStatus(
                        currentUserId,
                        "PENDING"
                );

        return requests.stream()
                .map(friendship -> {
                    User requester = userRepository
                            .findById(friendship.getRequesterId())
                            .orElseThrow(() -> new ResponseStatusException(
                                    HttpStatus.NOT_FOUND,
                                    "Nie znaleziono nadawcy zaproszenia"
                            ));

                    return Map.<String, Object>of(
                            "id", friendship.getId(),
                            "requesterId", requester.getId(),
                            "username", requester.getUsername(),
                            "avatarUrl", requester.getAvatarUrl() == null
                                    ? ""
                                    : requester.getAvatarUrl(),
                            "status", friendship.getStatus(),
                            "createdAt", friendship.getCreatedAt().toString()
                    );
                })
                .toList();
    }

    @PostMapping("/requests/{requestId}/respond")
    public ResponseEntity<?> respondToRequest(
            @PathVariable Long requestId,
            @jakarta.validation.Valid
            @RequestBody FriendshipResponseDto request,
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        Friendship friendship = friendshipRepository
                .findByIdAndAddresseeIdAndStatus(
                        requestId,
                        currentUserId,
                        "PENDING"
                )
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono oczekującego zaproszenia"
                ));

        if ("ACCEPT".equals(request.action())) {
            friendship.setStatus("ACCEPTED");
        } else {
            friendship.setStatus("REJECTED");
        }

        Friendship saved = friendshipRepository.save(friendship);

        return ResponseEntity.ok(
                Map.of(
                        "id", saved.getId(),
                        "requesterId", saved.getRequesterId(),
                        "addresseeId", saved.getAddresseeId(),
                        "status", saved.getStatus()
                )
        );
    }

    private Long getCurrentUserId(Authentication authentication) {
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Wymagane logowanie"
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowa tożsamość użytkownika"
            );
        }
    }



    @GetMapping
    public List<Map<String, Object>> getFriends(
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        List<Friendship> relations =
                friendshipRepository.findAcceptedFriends(currentUserId);

        return relations.stream()
                .map(friendship -> {
                    Long friendId =
                            friendship.getRequesterId().equals(currentUserId)
                                    ? friendship.getAddresseeId()
                                    : friendship.getRequesterId();

                    User friend = userRepository.findById(friendId)
                            .orElseThrow(() -> new ResponseStatusException(
                                    HttpStatus.NOT_FOUND,
                                    "Nie znaleziono użytkownika"
                            ));

                    Map<String, Object> result = new java.util.HashMap<>();
                    result.put("id", friend.getId());
                    result.put("username", friend.getUsername());
                    result.put("avatarUrl", friend.getAvatarUrl());

                    return result;
                })
                .toList();
    }

    @DeleteMapping("/{friendId}")
    public ResponseEntity<Void> removeFriend(
            @PathVariable Long friendId,
            Authentication authentication
    ) {
        Long currentUserId = getCurrentUserId(authentication);

        if (currentUserId.equals(friendId)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Nie możesz usunąć samego siebie ze znajomych"
            );
        }

        Friendship friendship = friendshipRepository
                .findAcceptedFriendshipBetween(currentUserId, friendId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono zaakceptowanej znajomości"
                ));

        friendshipRepository.delete(friendship);

        return ResponseEntity.noContent().build();
    }

}
