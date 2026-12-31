package pl.terenowagra.backend.auth;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

public class PasswordValidator
        implements ConstraintValidator<PasswordConstraint, String> {

    @Override
    public boolean isValid(
            String password,
            ConstraintValidatorContext context
    ) {
        if (password == null) {
            return false;
        }

        // Warunek 1: minimum 8 znaków
        boolean minimumDlugosc = password.length() >= 8
                && password.length() <= 72;

        // Warunek 2: wielka litera
        boolean wielkaLitera = password.matches("(?s).*\\p{Lu}.*");

        // Warunek 3: mała litera
        boolean malaLitera = password.matches("(?s).*\\p{Ll}.*");

        // Warunek 4: cyfra
        boolean cyfra = password.matches("(?s).*\\p{N}.*");

        // Warunek 5: znak specjalny
        boolean znakSpecjalny =
                password.matches("(?s).*[^\\p{L}\\p{N}].*");

        int liczbaSpelnionychWarunkow = 0;

        if (minimumDlugosc) liczbaSpelnionychWarunkow++;
        if (wielkaLitera) liczbaSpelnionychWarunkow++;
        if (malaLitera) liczbaSpelnionychWarunkow++;
        if (cyfra) liczbaSpelnionychWarunkow++;
        if (znakSpecjalny) liczbaSpelnionychWarunkow++;

        return liczbaSpelnionychWarunkow >= 4;
    }
}