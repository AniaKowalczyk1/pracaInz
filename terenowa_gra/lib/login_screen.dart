import 'package:flutter/material.dart';
import 'verify_email_screen.dart';
import 'auth_service.dart';
import 'forgot_password_screen.dart';
import 'notification_service.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;

  const LoginScreen({
    super.key,
    required this.onLoginSuccess,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _registerPasswordController = TextEditingController();

  bool _rejestracja = false;
  bool _ladowanie = false;
  bool _ukryjHaslo = true;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _registerPasswordController.dispose();
    super.dispose();
  }

  
  
    
  Future<void> _zaloguj() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _ladowanie = true);

    try {
      await AuthService.login(
        login: _loginController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      widget.onLoginSuccess();
    } catch (e) {
      if (!mounted) return;

      // Konto wymaga potwierdzenia adresu e-mail.
      if (e is ApiException &&
          e.statusCode == 403 &&
          e.data['emailVerified'] == false) {

        final email = e.data['email']?.toString();

        if (email == null || email.isEmpty) {
          _pokazBlad(
            Exception('Nie udało się pobrać adresu e-mail konta.'),
          );
          return;
        }

        String? resendError;
        bool codeSent = false;

        // Próbujemy automatycznie wysłać nowy kod.
        try {
          await AuthService.resendVerificationCode(
            email: email,
          );
          codeSent = true;
        } catch (resendException) {
          resendError = resendException.toString().replaceFirst(
            'Exception: ',
            '',
          );
        }

        if (!mounted) return;

        // Otwieramy ekran weryfikacji tylko jeden raz.
        final verified = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyEmailScreen(
              email: email,
              codeAlreadySent: codeSent,
            ),
          ),
        );

        if (!mounted) return;

        if (verified == true) {
          NotificationService.sukces(
            'Adres e-mail potwierdzony! Możesz się zalogować.',
          );
        }

        if (resendError != null) {
          NotificationService.blad(
            'Nie udało się wysłać nowego kodu: $resendError',
          );
        }
      } else {
        _pokazBlad(e);
      }
    } finally {
      if (mounted) {
        setState(() => _ladowanie = false);
      }
    }
  }




  Future<void> _zarejestruj() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _ladowanie = true);

    try {
      final email = _emailController.text.trim();
      final username = _usernameController.text.trim();

      await AuthService.register(
        username: username,
        email: email,
        password: _registerPasswordController.text,
      );

      if (!mounted) return;

      final verified = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => VerifyEmailScreen(email: email),
        ),
      );

      if (!mounted) return;

      if (verified == true) {
        setState(() {
          _rejestracja = false;
          _loginController.text = username;
          _passwordController.clear();
          _registerPasswordController.clear();
        });

        NotificationService.sukces(
          'Adres e-mail potwierdzony! Możesz się zalogować.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      _pokazBlad(e);
    } finally {
      if (mounted) {
        setState(() => _ladowanie = false);
      }
    }
  }

  void _pokazBlad(Object blad) {
    final tekst = blad.toString().replaceFirst(
      'Exception: ',
      '',
    );

    NotificationService.blad(tekst);
  }

  Widget _wskaznikSilyHasla() {
    final haslo = _registerPasswordController.text;
    final wynik = AuthService.ocenSileHasla(haslo);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),

        // Pięć animowanych segmentów
        Row(
          children: List.generate(5, (index) {
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 7,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(
                  color: index < wynik
                      ? AuthService.kolorSilyHasla(wynik)
                      : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
          }),
        ),

        const SizedBox(height: 8),

        // Opis siły hasła
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            AuthService.opisSilyHasla(wynik),
            key: ValueKey(wynik),
            style: TextStyle(
              color: AuthService.kolorSilyHasla(wynik),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Lista wymagań
        _wymaganieHasla(
          'Minimum 8 znaków',
          haslo.length >= 8,
        ),
        _wymaganieHasla(
          'Wielka litera (A-Z)',
          RegExp(r'[A-Z]').hasMatch(haslo),
        ),
        _wymaganieHasla(
          'Mała litera (a-z)',
          RegExp(r'[a-z]').hasMatch(haslo),
        ),
        _wymaganieHasla(
          'Cyfra (0-9)',
          RegExp(r'[0-9]').hasMatch(haslo),
        ),
        _wymaganieHasla(
          'Znak specjalny (!@#...)',
          RegExp(r'[^A-Za-z0-9]').hasMatch(haslo),
        ),
      ],
    );
  }

  Widget _wymaganieHasla(String tekst, bool spelnione) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(
              spelnione
                  ? Icons.check_circle
                  : Icons.circle_outlined,
              key: ValueKey(spelnione),
              size: 17,
              color: spelnione ? Colors.green : Colors.grey,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            tekst,
            style: TextStyle(
              color: spelnione ? Colors.green : Colors.grey,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 420,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.explore,
                      size: 76,
                      color: Colors.green,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Terenowa Gra',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _rejestracja
                          ? 'Utwórz nowe konto'
                          : 'Zaloguj się, aby rozpocząć przygodę',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),

                    if (_rejestracja) ...[
                      TextFormField(
                        controller: _usernameController,
                        decoration: const InputDecoration(
                          labelText: 'Nazwa użytkownika',
                          prefixIcon: Icon(Icons.person),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v == null ||
                              v.trim().length < 3) {
                            return 'Podaj co najmniej 3 znaki';
                          }
                          if (v.trim().length > 50) {
                            return 'Maksymalnie 50 znaków';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _emailController,
                        keyboardType:
                            TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Adres e-mail',
                          prefixIcon: Icon(Icons.email),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v == null ||
                              !RegExp(
                                r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                              ).hasMatch(v.trim())) {
                            return 'Podaj poprawny adres e-mail';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _registerPasswordController,
                        obscureText: _ukryjHaslo,

                        // Aktualizacja wskaźnika podczas wpisywania
                        onChanged: (wartosc) {
                          setState(() {});
                        },

                        decoration: InputDecoration(
                          labelText: 'Hasło (min. 8 znaków)',
                          prefixIcon: const Icon(Icons.lock),
                          border: const OutlineInputBorder(),

                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                _ukryjHaslo = !_ukryjHaslo;
                              });
                            },
                            icon: Icon(
                              _ukryjHaslo
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                          ),
                        ),

                        validator: (v) {
                          if (v == null || v.length < 8) {
                            return 'Hasło musi mieć co najmniej 8 znaków';
                          }
                          if (v.length > 72) {
                            return 'Hasło jest za długie';
                          }
                          return null;
                        },
                      ),

                      // Wskaźnik siły hasła
                      _wskaznikSilyHasla(),
                    ] else ...[
                      TextFormField(
                        controller: _loginController,
                        decoration: const InputDecoration(
                          labelText: 'Login lub e-mail',
                          prefixIcon: Icon(Icons.person),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty
                                ? 'Wpisz login lub e-mail'
                                : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _ukryjHaslo,
                        decoration: InputDecoration(
                          labelText: 'Hasło',
                          prefixIcon:
                              const Icon(Icons.lock),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                _ukryjHaslo = !_ukryjHaslo;
                              });
                            },
                            icon: Icon(
                              _ukryjHaslo
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            v == null || v.isEmpty
                                ? 'Wpisz hasło'
                                : null,
                      ),
                    ],
                    if (!_rejestracja)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _ladowanie
                              ? null
                              : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const ForgotPasswordScreen(),
                                    ),
                                  );
                                },
                          child: const Text('Nie pamiętasz hasła?'),
                        ),
                      ),

                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _ladowanie
                          ? null
                          : (_rejestracja
                              ? _zarejestruj
                              : _zaloguj),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: _ladowanie
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _rejestracja
                                    ? 'UTWÓRZ KONTO'
                                    : 'ZALOGUJ SIĘ',
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _ladowanie
                          ? null
                          : () {
                              setState(() {
                                _rejestracja = !_rejestracja;
                                _formKey.currentState?.reset();
                              });
                            },
                      child: Text(
                        _rejestracja
                            ? 'Masz już konto? Zaloguj się'
                            : 'Nie masz konta? Zarejestruj się',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
