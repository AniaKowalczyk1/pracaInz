package pl.terenowagra.backend.auth;

import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Service;

@Service
public class EmailService {

    private final JavaMailSender mailSender;

    public EmailService(JavaMailSender mailSender) {
        this.mailSender = mailSender;
    }

    public void sendVerificationCode(String email, String code) {
        SimpleMailMessage message = new SimpleMailMessage();

        message.setTo(email);
        message.setSubject("Potwierdź adres e-mail");
        message.setText(
                "Twój kod weryfikacyjny: " + code
                        + "\n\nKod jest ważny przez 15 minut."
        );

        mailSender.send(message);
    }


    public void sendPasswordResetCode(String email, String code) {
        SimpleMailMessage message = new SimpleMailMessage();

        message.setTo(email);
        message.setSubject("Resetowanie hasła");
        message.setText(
                "Otrzymaliśmy prośbę o zmianę hasła do Twojego konta.\n\n"
                        + "Twój kod resetujący hasło: " + code
                        + "\n\nKod jest ważny przez 15 minut."
                        + "\n\nJeśli nie prosiłeś o zmianę hasła, zignoruj tę wiadomość."
        );

        mailSender.send(message);
    }

}