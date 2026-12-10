
package pl.terenowagra.backend.auth;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Locale;
import java.util.Map;

@Service
public class AuthService {

    private static final long REFRESH_TOKEN_DAYS = 30;

    private static final int MAX_EMAILS_PER_HOUR = 5;
    private static final int RESEND_COOLDOWN_SECONDS = 60;
    private static final int VERIFICATION_CODE_MINUTES = 15;
    private static final int MAX_VERIFICATION_ATTEMPTS = 5;

    private static final int RESET_CODE_MINUTES = 15;
    private static final int MAX_RESET_ATTEMPTS = 5;
    private static final int RESET_COOLDOWN_SECONDS = 60;
    private static final int MAX_RESET_EMAILS_PER_HOUR = 5;

    private final UserRepository userRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final EmailVerificationTokenRepository emailVerificationTokenRepository;
    private final EmailService emailService;
    private final PasswordResetTokenRepository passwordResetTokenRepository;

    private final SecureRandom secureRandom = new SecureRandom();

    public AuthService(
            UserRepository userRepository,
            RefreshTokenRepository refreshTokenRepository,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            EmailVerificationTokenRepository emailVerificationTokenRepository,
            EmailService emailService,
            PasswordResetTokenRepository passwordResetTokenRepository
    ) {
        this.userRepository = userRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.emailVerificationTokenRepository = emailVerificationTokenRepository;
        this.emailService = emailService;
        this.passwordResetTokenRepository = passwordResetTokenRepository;
    }

    // =========================================================
    // REJESTRACJA
    // =========================================================

    @Transactional
    public ResponseEntity<?> register(
            AuthController.RegisterRequest request
    ) {
        String username = request.username().trim();
        String email = request.email().trim().toLowerCase(Locale.ROOT);

        if (userRepository.existsByUsername(username)) {
            return ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(Map.of(
                            "message",
                            "Ta nazwa użytkownika jest już zajęta"
                    ));
        }

        if (userRepository.existsByEmailIgnoreCase(email)) {
            return ResponseEntity
                    .status(HttpStatus.CONFLICT)
                    .body(Map.of(
                            "message",
                            "Konto z tym adresem e-mail już istnieje"
                    ));
        }

        User user = new User();
        user.setUsername(username);
        user.setEmail(email);
        user.setPasswordHash(passwordEncoder.encode(request.password()));

        User savedUser = userRepository.save(user);

        sendVerificationCode(savedUser);

        return ResponseEntity
                .status(HttpStatus.CREATED)
                .body(Map.of(
                        "id", savedUser.getId(),
                        "username", savedUser.getUsername(),
                        "email", savedUser.getEmail(),
                        "message", "Konto zostało utworzone. Sprawdź pocztę i potwierdź adres e-mail."
                ));
    }

    private void sendVerificationCode(User user) {
        Instant now = Instant.now();

        // Unieważniamy poprzedni kod.
        emailVerificationTokenRepository
                .findTopByUser_IdAndVerifiedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
                        user.getId()
                )
                .ifPresent(oldToken -> {
                    oldToken.setInvalidatedAt(now);
                    emailVerificationTokenRepository.save(oldToken);
                });

        // Wymuszamy wykonanie UPDATE przed INSERT nowego kodu.
        emailVerificationTokenRepository.flush();

        int number = secureRandom.nextInt(1_000_000);
        String code = String.format("%06d", number);

        EmailVerificationToken token = new EmailVerificationToken();

        token.setUser(user);
        token.setCodeHash(passwordEncoder.encode(code));
        token.setCreatedAt(now);
        token.setSentAt(now);
        token.setExpiresAt(
                now.plusSeconds(VERIFICATION_CODE_MINUTES * 60L)
        );
        token.setAttempts(0);

        emailVerificationTokenRepository.save(token);

        emailService.sendVerificationCode(user.getEmail(), code);
    }

    // =========================================================
    // WERYFIKACJA E-MAILA
    // =========================================================

    @Transactional
    public ResponseEntity<Map<String, String>> verifyEmail(
            AuthController.VerifyEmailRequest request
    ) {
        String email = request.email().trim().toLowerCase(Locale.ROOT);

        User user = userRepository.findByEmailIgnoreCaseForUpdate(email)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Nieprawidłowy kod lub adres e-mail"
                ));

        if (user.isEmailVerified()) {
            return ResponseEntity.ok(Map.of(
                    "message", "Adres e-mail jest już zweryfikowany"
            ));
        }

        EmailVerificationToken token =
                emailVerificationTokenRepository
                        .findTopByUser_IdAndVerifiedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
                                user.getId()
                        )
                        .orElseThrow(() -> new ResponseStatusException(
                                HttpStatus.BAD_REQUEST,
                                "Nie znaleziono aktywnego kodu. Poproś o nowy."
                        ));

        if (!token.getExpiresAt().isAfter(Instant.now())) {
            return ResponseEntity.badRequest().body(Map.of(
                    "message", "Kod wygasł. Poproś o wysłanie nowego."
            ));
        }

        if (token.getAttempts() >= MAX_VERIFICATION_ATTEMPTS) {
            return ResponseEntity.badRequest().body(Map.of(
                    "message", "Wykorzystano wszystkie próby. Poproś o nowy kod."
            ));
        }

        if (!passwordEncoder.matches(request.code(), token.getCodeHash())) {
            token.setAttempts(token.getAttempts() + 1);

            emailVerificationTokenRepository.save(token);

            int remainingAttempts =
                    MAX_VERIFICATION_ATTEMPTS - token.getAttempts();

            return ResponseEntity.badRequest().body(Map.of(
                    "message",
                    remainingAttempts > 0
                            ? "Nieprawidłowy kod. Pozostało prób: " + remainingAttempts
                            : "Nieprawidłowy kod. Wykorzystano wszystkie próby. Poproś o nowy kod."
            ));
        }

        // Kod jest poprawny – weryfikujemy konto.
        user.setEmailVerified(true);
        token.setVerifiedAt(Instant.now());

        userRepository.save(user);
        emailVerificationTokenRepository.save(token);

        return ResponseEntity.ok(Map.of(
                "message", "Adres e-mail został pomyślnie zweryfikowany"
        ));
    }

    @Transactional
    public ResponseEntity<Map<String, String>> resendVerification(
            AuthController.ResendVerificationRequest request
    ) {
        String email = request.email()
                .trim()
                .toLowerCase(Locale.ROOT);

        User user = userRepository.findByEmailIgnoreCaseForUpdate(email)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Nie można wysłać kodu weryfikacyjnego"
                ));

        if (user.isEmailVerified()) {
            return ResponseEntity.ok(Map.of(
                    "message",
                    "Adres e-mail jest już zweryfikowany"
            ));
        }

        Instant now = Instant.now();

        var lastToken = emailVerificationTokenRepository
                .findTopByUser_IdOrderBySentAtDesc(user.getId());

        if (lastToken.isPresent()) {
            Instant lastSentAt = lastToken.get().getSentAt();

            if (lastSentAt.plusSeconds(RESEND_COOLDOWN_SECONDS)
                    .isAfter(now)) {

                return ResponseEntity
                        .status(HttpStatus.TOO_MANY_REQUESTS)
                        .body(Map.of(
                                "message",
                                "Odczekaj 60 sekund przed wysłaniem kolejnego kodu."
                        ));
            }
        }

        Instant oneHourAgo = now.minusSeconds(60 * 60);

        long sentCount =
                emailVerificationTokenRepository
                        .countByUser_IdAndSentAtGreaterThanEqual(
                                user.getId(),
                                oneHourAgo
                        );

        if (sentCount >= MAX_EMAILS_PER_HOUR) {
            return ResponseEntity
                    .status(HttpStatus.TOO_MANY_REQUESTS)
                    .body(Map.of(
                            "message",
                            "Wykorzystano limit 5 kodów na godzinę. Spróbuj później."
                    ));
        }

        sendVerificationCode(user);

        return ResponseEntity.ok(Map.of(
                "message",
                "Wysłaliśmy nowy kod weryfikacyjny na Twój adres e-mail."
        ));
    }

    // =========================================================
    // RESETOWANIE HASŁA
    // =========================================================

    private void sendPasswordResetCode(User user) {
        Instant now = Instant.now();

        passwordResetTokenRepository
                .findTopByUser_IdAndUsedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
                        user.getId()
                )
                .ifPresent(oldToken -> {
                    oldToken.setInvalidatedAt(now);
                    passwordResetTokenRepository.save(oldToken);
                });

        passwordResetTokenRepository.flush();

        int number = secureRandom.nextInt(1_000_000);
        String code = String.format("%06d", number);

        PasswordResetToken token = new PasswordResetToken();

        token.setUser(user);
        token.setCodeHash(passwordEncoder.encode(code));
        token.setCreatedAt(now);
        token.setSentAt(now);
        token.setExpiresAt(
                now.plusSeconds(RESET_CODE_MINUTES * 60L)
        );
        token.setAttempts(0);

        passwordResetTokenRepository.save(token);

        emailService.sendPasswordResetCode(user.getEmail(), code);
    }

    @Transactional
    public ResponseEntity<Map<String, String>> forgotPassword(
            AuthController.ForgotPasswordRequest request
    ) {
        String email = request.email()
                .trim()
                .toLowerCase(Locale.ROOT);

        String message =
                "Jeśli konto z podanym adresem istnieje, wysłaliśmy instrukcje resetowania hasła.";

        var optionalUser = userRepository.findByEmailIgnoreCaseForUpdate(email);

        if (optionalUser.isEmpty()) {
            return ResponseEntity.ok(Map.of("message", message));
        }

        User user = optionalUser.get();

        if (!user.isActive()) {
            return ResponseEntity.ok(Map.of("message", message));
        }

        Instant now = Instant.now();

        var lastToken = passwordResetTokenRepository
                .findTopByUser_IdOrderBySentAtDesc(user.getId());

        if (lastToken.isPresent()
                && lastToken.get().getSentAt()
                .plusSeconds(RESET_COOLDOWN_SECONDS).isAfter(now)) {
            return ResponseEntity.ok(Map.of("message", message));
        }

        long sentCount =
                passwordResetTokenRepository
                        .countByUser_IdAndSentAtGreaterThanEqual(
                                user.getId(),
                                now.minusSeconds(3600)
                        );

        if (sentCount >= MAX_RESET_EMAILS_PER_HOUR) {
            return ResponseEntity.ok(Map.of("message", message));
        }

        sendPasswordResetCode(user);

        return ResponseEntity.ok(Map.of("message", message));
    }

    @Transactional
    public ResponseEntity<Map<String, String>> resetPassword(
            AuthController.ResetPasswordRequest request
    ) {
        String email = request.email()
                .trim()
                .toLowerCase(Locale.ROOT);

        User user = userRepository.findByEmailIgnoreCaseForUpdate(email)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Nieprawidłowy kod lub adres e-mail."
                ));

        PasswordResetToken token =
                passwordResetTokenRepository
                        .findTopByUser_IdAndUsedAtIsNullAndInvalidatedAtIsNullOrderByCreatedAtDesc(
                                user.getId()
                        )
                        .orElseThrow(() -> new ResponseStatusException(
                                HttpStatus.BAD_REQUEST,
                                "Nie znaleziono aktywnego kodu resetującego."
                        ));

        Instant now = Instant.now();

        if (!token.getExpiresAt().isAfter(now)) {
            return ResponseEntity.badRequest().body(Map.of(
                    "message", "Kod wygasł. Poproś o nowy."
            ));
        }

        if (token.getAttempts() >= MAX_RESET_ATTEMPTS) {
            return ResponseEntity.badRequest().body(Map.of(
                    "message", "Wykorzystano wszystkie próby. Poproś o nowy kod."
            ));
        }

        if (!passwordEncoder.matches(
                request.code(),
                token.getCodeHash()
        )) {
            token.setAttempts(token.getAttempts() + 1);
            passwordResetTokenRepository.save(token);

            int remaining = MAX_RESET_ATTEMPTS - token.getAttempts();

            return ResponseEntity.badRequest().body(Map.of(
                    "message",
                    remaining > 0
                            ? "Nieprawidłowy kod. Pozostało prób: " + remaining
                            : "Nieprawidłowy kod. Poproś o nowy."
            ));
        }

        user.setPasswordHash(
                passwordEncoder.encode(request.newPassword())
        );

        token.setUsedAt(now);

        userRepository.save(user);
        passwordResetTokenRepository.save(token);

        // Unieważniamy wszystkie aktywne sesje użytkownika.
        refreshTokenRepository.revokeAllByUserId(user.getId(), now);

        return ResponseEntity.ok(Map.of(
                "message", "Hasło zostało pomyślnie zmienione. Możesz się zalogować."
        ));
    }

    // =========================================================
    // LOGOWANIE
    // =========================================================

    @Transactional
    public ResponseEntity<?> login(
            AuthController.LoginRequest request
    ) {
        String login = request.login().trim();

        User user = userRepository.findByUsername(login)
                .or(() -> userRepository.findByEmailIgnoreCase(login))
                .filter(User::isActive)
                .filter(u -> passwordEncoder.matches(
                        request.password(), u.getPasswordHash()
                ))
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Nieprawidłowy login lub hasło"
                ));

        if (!user.isEmailVerified()) {
            return ResponseEntity
                    .status(HttpStatus.FORBIDDEN)
                    .body(Map.of(
                            "message", "Najpierw potwierdź swój adres e-mail",
                            "emailVerified", false,
                            "email", user.getEmail()
                    ));
        }

        String refreshToken = createRefreshToken(user);

        return ResponseEntity.ok(tokenResponse(user, refreshToken));
    }

    // =========================================================
    // ODŚWIEŻANIE TOKENU
    // =========================================================

    @Transactional
    public Map<String, Object> refresh(
            AuthController.RefreshRequest request
    ) {
        String hash = hashToken(request.refreshToken());

        RefreshToken stored = refreshTokenRepository.findByTokenHash(hash)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Sesja jest nieprawidłowa lub wygasła"
                ));

        if (stored.getRevokedAt() != null
                || !stored.getExpiresAt().isAfter(Instant.now())
                || !stored.getUser().isActive()) {
            throw new ResponseStatusException(
                    HttpStatus.UNAUTHORIZED,
                    "Sesja jest nieprawidłowa lub wygasła"
            );
        }

        // Rotacja: stary token przestaje być ważny.
        stored.setRevokedAt(Instant.now());
        refreshTokenRepository.save(stored);

        User user = stored.getUser();
        String newRefreshToken = createRefreshToken(user);

        return tokenResponse(user, newRefreshToken);
    }

    // =========================================================
    // WYLOGOWANIE
    // =========================================================

    @Transactional
    public Map<String, String> logout(
            AuthController.LogoutRequest request
    ) {
        String hash = hashToken(request.refreshToken());

        refreshTokenRepository.findByTokenHash(hash).ifPresent(token -> {
            if (token.getRevokedAt() == null) {
                token.setRevokedAt(Instant.now());
                refreshTokenRepository.save(token);
            }
        });

        return Map.of("message", "Wylogowano");
    }

    // =========================================================
    // METODY POMOCNICZE DOTYCZĄCE TOKENÓW
    // =========================================================

    private String createRefreshToken(User user) {
        byte[] randomBytes = new byte[32];
        secureRandom.nextBytes(randomBytes);

        String rawToken = Base64.getUrlEncoder()
                .withoutPadding()
                .encodeToString(randomBytes);

        RefreshToken token = new RefreshToken();
        token.setUser(user);
        token.setTokenHash(hashToken(rawToken));
        token.setExpiresAt(
                Instant.now().plusSeconds(REFRESH_TOKEN_DAYS * 24 * 60 * 60)
        );

        refreshTokenRepository.save(token);

        // Oryginalny token zwracamy użytkownikowi tylko raz.
        return rawToken;
    }

    private Map<String, Object> tokenResponse(
            User user,
            String refreshToken
    ) {
        return Map.of(
                "accessToken", jwtService.createAccessToken(user),
                "tokenType", "Bearer",
                "expiresIn", jwtService.getAccessTokenExpiresInSeconds(),
                "refreshToken", refreshToken,
                "refreshTokenExpiresIn", REFRESH_TOKEN_DAYS * 24 * 60 * 60,
                "user", Map.of(
                        "id", user.getId(),
                        "username", user.getUsername(),
                        "email", user.getEmail()
                )
        );
    }

    private String hashToken(String token) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.UTF_8));

            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(
                    "Brak obsługi SHA-256", e
            );
        }
    }
}
