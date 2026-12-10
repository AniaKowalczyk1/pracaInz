
package pl.terenowagra.backend.territory;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import pl.terenowagra.backend.activity.ActivityRepository;
import pl.terenowagra.backend.friends.FriendshipRepository;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/activities")
public class TerritoryController {

    private final ActivityRepository activityRepository;
    private final TerritoryService territoryService;
    private final H3Service h3Service;
    private final FriendshipRepository friendshipRepository;

    public TerritoryController(
            ActivityRepository activityRepository,
            TerritoryService territoryService,
            H3Service h3Service,
            FriendshipRepository friendshipRepository
    ) {
        this.activityRepository = activityRepository;
        this.territoryService = territoryService;
        this.h3Service = h3Service;
        this.friendshipRepository = friendshipRepository;
    }


    @PostMapping("/{activityId}/territory/claim")
    public ResponseEntity<?> zdobadzPola(
            @PathVariable Long activityId,
            Authentication authentication
    ) {
        System.out.println("=== TERRITORY CLAIM ===");
        System.out.println("Authentication: " + authentication);
        System.out.println("Authenticated: " +
                (authentication != null && authentication.isAuthenticated()));

        if (authentication == null
                || !authentication.isAuthenticated()) {
            return ResponseEntity.status(401).build();
        }

        final Long userId;

        try {
            userId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException ex) {
            return ResponseEntity.status(401)
                    .body(Map.of("error", "Nieprawidłowy identyfikator użytkownika"));
        }

        boolean nalezyDoUzytkownika =
                activityRepository.findByIdAndUserId(activityId, userId)
                        .isPresent();

        if (!nalezyDoUzytkownika) {
            return ResponseEntity.notFound().build();
        }

        try {
            int nowePola = territoryService.zdobadzPola(
                    activityId,
                    userId
            );

            return ResponseEntity.ok(
                    Map.of(
                            "activityId", activityId,
                            "newlyClaimedCells", nowePola,
                            "resolution", 10
                    )
            );
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest()
                    .body(Map.of("error", ex.getMessage()));
        }
    }



    @GetMapping("/territory/cells")
    public Map<String, Object> pobierzZdobytePola(
            Authentication authentication) {

        if (authentication == null
                || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long userId;

        try {
            userId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        return Map.of(
                "cells",
                territoryService.pobierzZdobytePola(userId)
        );
    }


    @GetMapping("/territory/geometry")
    public Map<String, Object> pobierzGeometriePol(
            Authentication authentication) {

        if (authentication == null
                || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long userId;

        try {
            userId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        List<Map<String, Object>> pola =
                territoryService.pobierzZdobytePola(userId)
                        .stream()
                        .map(cellId -> {
                            Map<String, Object> pole = new java.util.HashMap<>();
                            pole.put("cellId", cellId);
                            pole.put(
                                    "vertices",
                                    h3Service.pobierzGranicePola(cellId)
                            );
                            return pole;
                        })
                        .toList();

        return Map.of("cells", pola);
    }

    @GetMapping("/territory/user/{userId}/geometry")
    public Map<String, Object> pobierzGeometrieGracza(
            @PathVariable Long userId,
            Authentication authentication
    ) {

        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {

            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long currentUserId;

        try {
            currentUserId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        // Można pobierać własne pola bez sprawdzania znajomości.
        boolean pobieraWlasnePola = currentUserId.equals(userId);

        // Pola innego gracza są dostępne tylko dla zaakceptowanych znajomych.
        if (!pobieraWlasnePola) {
            boolean czyZnajomi = friendshipRepository
                    .findAcceptedFriendshipBetween(currentUserId, userId)
                    .isPresent();

            if (!czyZnajomi) {
                throw new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza."
                );
            }
        }

        List<Map<String, Object>> pola =
                territoryService.pobierzGeometriePol(userId);

        return Map.of(
                "userId", userId,
                "count", pola.size(),
                "cells", pola
        );
    }

    @GetMapping("/territory/grid")
    public ResponseEntity<Map<String, Object>> pobierzSiatke(
            @RequestParam double minLat,
            @RequestParam double minLng,
            @RequestParam double maxLat,
            @RequestParam double maxLng
    ) {
        try {
            List<Map<String, Object>> komorki =
                    territoryService.pobierzSiatkeZWlascicielami(
                            minLat,
                            minLng,
                            maxLat,
                            maxLng
                    );

            return ResponseEntity.ok(Map.of("cells", komorki));
        } catch (IllegalArgumentException ex) {
            return ResponseEntity.badRequest().body(
                    Map.of("error", ex.getMessage())
            );
        }
    }

    @GetMapping("/territory/history")
    public Map<String, Object> pobierzHistorie(
            Authentication authentication
    ) {

        if (authentication == null
                || !authentication.isAuthenticated()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long userId;

        try {
            userId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        List<Map<String, Object>> historia =
                territoryService.pobierzHistorie(userId);

        long aktywne = historia.stream()
                .filter(wpis -> Boolean.TRUE.equals(wpis.get("active")))
                .count();

        long utracone = historia.size() - aktywne;

        return Map.of(
                "history", historia,
                "totalClaims", historia.size(),
                "activeClaims", aktywne,
                "lostClaims", utracone
        );
    }


    @GetMapping("/territory/user/{userId}/history")
    public Map<String, Object> pobierzHistorieGracza(
            @PathVariable Long userId,
            Authentication authentication
    ) {
        if (authentication == null
                || !authentication.isAuthenticated()
                || authentication.getName() == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        final Long currentUserId;

        try {
            currentUserId = Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }

        // Własną historię można pobierać bez sprawdzania znajomości.
        boolean pobieraWlasnaHistorie = currentUserId.equals(userId);

        // Historię innego gracza mogą pobierać tylko zaakceptowani znajomi.
        if (!pobieraWlasnaHistorie) {
            boolean czyZnajomi = friendshipRepository
                    .findAcceptedFriendshipBetween(currentUserId, userId)
                    .isPresent();

            if (!czyZnajomi) {
                throw new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono gracza."
                );
            }
        }

        List<Map<String, Object>> historia =
                territoryService.pobierzHistorie(userId);

        long aktywne = historia.stream()
                .filter(wpis -> Boolean.TRUE.equals(wpis.get("active")))
                .count();

        long utracone = historia.size() - aktywne;

        return Map.of(
                "userId", userId,
                "history", historia,
                "totalClaims", historia.size(),
                "activeClaims", aktywne,
                "lostClaims", utracone
        );
    }


}
