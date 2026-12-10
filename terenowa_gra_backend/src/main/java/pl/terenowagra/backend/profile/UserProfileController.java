package pl.terenowagra.backend.profile;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import pl.terenowagra.backend.auth.User;
import pl.terenowagra.backend.auth.UserRepository;

import java.util.Locale;
import java.util.Map;

@RestController
@RequestMapping("/api/users/me")
public class UserProfileController {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;

    public UserProfileController(
            UserRepository userRepository,
            PasswordEncoder passwordEncoder
    ) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
    }

    // =====================================================
    // MODELE DANYCH
    // =====================================================

    public record UserProfileResponse(
            Long id,
            String username,
            String email,
            String avatarUrl
    ) {}

    public record UpdateUsernameRequest(
            @NotBlank(message = "Nazwa użytkownika nie może być pusta.")
            @Size(
                    min = 3,
                    max = 50,
                    message = "Nazwa użytkownika musi mieć od 3 do 50 znaków."
            )
            String username
    ) {}

    public record UpdateEmailRequest(
            @NotBlank(message = "Adres e-mail nie może być pusty.")
            @Email(message = "Podaj prawidłowy adres e-mail.")
            @Size(max = 255)
            String email
    ) {}

    public record ChangePasswordRequest(
            @NotBlank
            String currentPassword,

            @NotBlank
            @Size(min = 8, max = 72)
            String newPassword,

            @NotBlank
            String confirmPassword
    ) {}

    // =====================================================
    // METODY POMOCNICZE
    // =====================================================
    private int ocenSileHasla(String haslo) {
        int wynik = 0;

        if (haslo.length() >= 8) {
            wynik++;
        }

        boolean wielkaLitera = false;
        boolean malaLitera = false;
        boolean cyfra = false;
        boolean znakSpecjalny = false;

        for (char znak : haslo.toCharArray()) {
            if (Character.isUpperCase(znak)) {
                wielkaLitera = true;
            } else if (Character.isLowerCase(znak)) {
                malaLitera = true;
            } else if (Character.isDigit(znak)) {
                cyfra = true;
            } else {
                znakSpecjalny = true;
            }
        }

        if (wielkaLitera) wynik++;
        if (malaLitera) wynik++;
        if (cyfra) wynik++;
        if (znakSpecjalny) wynik++;

        return wynik;
    }

    private Long getUserId(Authentication authentication) {
        if (authentication == null
                || !authentication.isAuthenticated()) {

            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Musisz się zalogować."
            );
        }

        try {
            return Long.parseLong(authentication.getName());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Nieprawidłowy użytkownik."
            );
        }
    }

    private User getUser(Long userId) {
        return userRepository.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Nie znaleziono użytkownika."
                ));
    }

    private UserProfileResponse toResponse(User user) {
        return new UserProfileResponse(
                user.getId(),
                user.getUsername(),
                user.getEmail(),
                user.getAvatarUrl()
        );
    }

    // =====================================================
    // POBIERANIE PROFILU
    // GET /api/users/me
    // =====================================================

    @GetMapping
    public UserProfileResponse getMyProfile(
            Authentication authentication
    ) {
        Long userId = getUserId(authentication);
        User user = getUser(userId);

        return toResponse(user);
    }

    // =====================================================
    // ZMIANA NAZWY UŻYTKOWNIKA
    // PATCH /api/users/me/username
    // =====================================================

    @PatchMapping("/username")
    public ResponseEntity<?> updateUsername(
            @Valid @RequestBody UpdateUsernameRequest request,
            Authentication authentication
    ) {
        Long userId = getUserId(authentication);
        User user = getUser(userId);

        String username = request.username().trim();

        if (username.equals(user.getUsername())) {
            return ResponseEntity.ok(toResponse(user));
        }

        if (userRepository.existsByUsernameAndIdNot(
                username,
                userId
        )) {
            return ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(Map.of(
                            "message",
                            "Ta nazwa użytkownika jest już zajęta."
                    ));
        }

        user.setUsername(username);

        User savedUser = userRepository.save(user);

        return ResponseEntity.ok(toResponse(savedUser));
    }

    // =====================================================
    // ZMIANA ADRESU E-MAIL
    // PATCH /api/users/me/email
    // =====================================================

    @PatchMapping("/email")
    public ResponseEntity<?> updateEmail(
            @Valid @RequestBody UpdateEmailRequest request,
            Authentication authentication
    ) {
        Long userId = getUserId(authentication);
        User user = getUser(userId);

        // Normalizujemy e-mail, aby uniknąć duplikatów
        // różniących się wyłącznie wielkością liter.
        String email = request.email()
                .trim()
                .toLowerCase(Locale.ROOT);

        // Jeśli adres się nie zmienił, nie zapisujemy go ponownie.
        if (email.equalsIgnoreCase(user.getEmail())) {
            return ResponseEntity.ok(toResponse(user));
        }

        // Sprawdzamy, czy inny użytkownik ma już ten adres.
        if (userRepository.existsByEmailIgnoreCaseAndIdNot(
                email,
                userId
        )) {
            return ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(Map.of(
                            "message",
                            "Konto z tym adresem e-mail już istnieje."
                    ));
        }

        user.setEmail(email);

        User savedUser = userRepository.save(user);

        return ResponseEntity.ok(toResponse(savedUser));
    }

    // =====================================================
    // ZMIANA HASŁA
    // PUT /api/users/me/password
    // =====================================================

    @PutMapping("/password")
    public ResponseEntity<?> changePassword(
            @Valid @RequestBody ChangePasswordRequest request,
            Authentication authentication
    ) {
        Long userId = getUserId(authentication);
        User user = getUser(userId);

        if (!passwordEncoder.matches(
                request.currentPassword(),
                user.getPasswordHash()
        )) {
            return ResponseEntity
                    .badRequest()
                    .body(Map.of(
                            "message",
                            "Aktualne hasło jest nieprawidłowe."
                    ));
        }

        if (!request.newPassword().equals(
                request.confirmPassword()
        )) {
            return ResponseEntity
                    .badRequest()
                    .body(Map.of(
                            "message",
                            "Nowe hasła nie są identyczne."
                    ));
        }

        // Sprawdzamy siłę nowego hasła
        if (ocenSileHasla(request.newPassword()) < 4) {
            return ResponseEntity
                    .badRequest()
                    .body(Map.of(
                            "message",
                            "Hasło jest za słabe. Musi spełniać przynajmniej 4 z 5 wymagań."
                    ));
        }

        if (passwordEncoder.matches(
                request.newPassword(),
                user.getPasswordHash()
        )) {
            return ResponseEntity
                    .badRequest()
                    .body(Map.of(
                            "message",
                            "Nowe hasło musi być inne niż aktualne."
                    ));
        }

        user.setPasswordHash(
                passwordEncoder.encode(request.newPassword())
        );

        userRepository.save(user);

        return ResponseEntity.ok(
                Map.of(
                        "message",
                        "Hasło zostało zmienione."
                )
        );
    }
}