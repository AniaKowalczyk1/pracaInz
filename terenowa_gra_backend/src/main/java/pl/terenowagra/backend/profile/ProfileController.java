
package pl.terenowagra.backend.profile;

import org.springframework.http.MediaType;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;
import pl.terenowagra.backend.profile.dto.ProfileDashboardResponse;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import java.util.UUID;

@RestController
@RequestMapping("/api/profile")
public class ProfileController {

    private final JdbcTemplate jdbcTemplate;
    private final ProfileDashboardService profileDashboardService;

    private final Path katalogAvatarow =
            Path.of("uploads", "avatars")
                    .toAbsolutePath()
                    .normalize();

    public ProfileController(JdbcTemplate jdbcTemplate, ProfileDashboardService profileDashboardService) {
        this.jdbcTemplate = jdbcTemplate;
        this.profileDashboardService = profileDashboardService;
    }

    @GetMapping("/me")
    public Map<String, Object> pobierzProfil(
            Authentication authentication
    ) {
        long userId = pobierzUserId(authentication);

        return jdbcTemplate.queryForObject(
                """
                SELECT id, username, avatar_url
                FROM users
                WHERE id = ? AND is_active = TRUE
                """,
                (rs, rowNum) -> Map.of(
                        "id", rs.getLong("id"),
                        "username", rs.getString("username"),
                        "avatarUrl",
                        rs.getString("avatar_url") == null
                                ? ""
                                : rs.getString("avatar_url")
                ),
                userId
        );
    }

    @PostMapping(
            value = "/me/avatar",
            consumes = MediaType.MULTIPART_FORM_DATA_VALUE
    )
    public Map<String, String> ustawAvatar(
            @RequestParam("file") MultipartFile file,
            Authentication authentication
    ) throws IOException {
        System.out.println("AVATAR CONTROLLER: rozpoczęto obsługę uploadu");
        long userId = pobierzUserId(authentication);

        System.out.println(">>> PROFILE: userId = " + userId);
        System.out.println(">>> PROFILE: file isEmpty = " + file.isEmpty());
        System.out.println(">>> PROFILE: contentType = " + file.getContentType());
        System.out.println(">>> PROFILE: file size = " + file.getSize());

        if (file.isEmpty() || file.getSize() > 5 * 1024 * 1024) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Zdjęcie musi mieć rozmiar od 1 bajta do 5 MB"
            );
        }

        String contentType = file.getContentType();

        String rozszerzenie = switch (
                contentType == null ? "" : contentType
                ) {
            case "image/jpeg" -> ".jpg";
            case "image/png" -> ".png";
            case "image/webp" -> ".webp";
            default -> throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Dozwolone formaty: JPG, PNG, WEBP"
            );
        };

        // Sprawdź, czy plik rzeczywiście jest obrazem.
        try (var input = file.getInputStream()) {
            if (javax.imageio.ImageIO.read(input) == null) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Nieprawidłowy plik obrazu"
                );
            }
        }

        Files.createDirectories(katalogAvatarow);

        String nazwaPliku =
                userId + "-" + UUID.randomUUID() + rozszerzenie;

        Path plik = katalogAvatarow.resolve(nazwaPliku)
                .normalize();

        if (!plik.startsWith(katalogAvatarow)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Nieprawidłowa ścieżka pliku"
            );
        }

        file.transferTo(plik);

        String avatarUrl = "/uploads/avatars/" + nazwaPliku;

        try {
            jdbcTemplate.update(
                    "UPDATE users SET avatar_url = ? WHERE id = ?",
                    avatarUrl,
                    userId
            );
        } catch (RuntimeException e) {
            Files.deleteIfExists(plik);
            throw e;
        }

        return Map.of("avatarUrl", avatarUrl);
    }

    @DeleteMapping("/me/avatar")
    public Map<String, String> usunAvatar(
            Authentication authentication
    ) {
        long userId = pobierzUserId(authentication);

        jdbcTemplate.update(
                "UPDATE users SET avatar_url = NULL WHERE id = ?",
                userId
        );

        return Map.of("message", "Avatar usunięty");
    }

    private long pobierzUserId(Authentication authentication) {
        if (authentication == null) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException e) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik w tokenie"
            );
        }
    }

    @GetMapping("/dashboard")
    public ResponseEntity<ProfileDashboardResponse> getDashboard(
            Authentication authentication
    ) {
        long userId = pobierzUserId(authentication);

        return ResponseEntity.ok(
                profileDashboardService.getDashboard(userId)
        );
    }
}
