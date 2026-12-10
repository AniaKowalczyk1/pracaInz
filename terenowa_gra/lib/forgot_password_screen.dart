
import 'package:flutter/material.dart';
import 'auth_service.dart';
import 'notification_service.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState
    extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  bool _hidePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      await AuthService.forgotPassword(
        email: _emailController.text.trim(),
      );

      if (!mounted) return;

      setState(() => _codeSent = true);

      NotificationService.informacja(
        'Jeśli konto istnieje, wysłaliśmy kod na podany adres e-mail.',
      );
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);

    try {
      await AuthService.resetPassword(
        email: _emailController.text.trim(),
        code: _codeController.text.trim(),
        newPassword: _passwordController.text,
      );

      if (!mounted) return;

      NotificationService.sukces(
        'Hasło zostało zmienione. Możesz się zalogować.',
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _showError(Object error) {
    final message = error.toString().replaceFirst(
      'Exception: ',
      '',
    );

    NotificationService.blad(message);
  }

  int _ocenSileHasla(String haslo) {
  int wynik = 0;

  if (haslo.length >= 8) wynik++;
  if (RegExp(r'[A-Z]').hasMatch(haslo)) wynik++;
  if (RegExp(r'[a-z]').hasMatch(haslo)) wynik++;
  if (RegExp(r'[0-9]').hasMatch(haslo)) wynik++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(haslo)) wynik++;

  return wynik;
}

String _opisSilyHasla(int wynik) {
  if (_passwordController.text.isEmpty) {
    return 'Nie wpisano hasła';
  }
  if (wynik <= 2) return 'Słabe hasło';
  if (wynik == 3) return 'Średnie hasło';
  if (wynik == 4) return 'Silne hasło';

  return 'Bardzo silne hasło';
}

Color _kolorSilyHasla(int wynik) {
  if (wynik <= 2) return Colors.red;
  if (wynik == 3) return Colors.orange;
  if (wynik == 4) return Colors.lightGreen;
  return Colors.green;
}

Widget _wskaznikSilyHasla() {
  final haslo = _passwordController.text;
  final wynik = _ocenSileHasla(haslo);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 10),

      Row(
        children: List.generate(5, (index) {
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 7,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                color: index < wynik
                    ? _kolorSilyHasla(wynik)
                    : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        }),
      ),

      const SizedBox(height: 8),

      AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: Text(
          _opisSilyHasla(wynik),
          key: ValueKey(wynik),
          style: TextStyle(
            color: _kolorSilyHasla(wynik),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),

      const SizedBox(height: 10),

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
      appBar: AppBar(
        title: const Text('Odzyskiwanie hasła'),
      ),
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.lock_reset,
                      size: 76,
                      color: Colors.green,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      _codeSent
                          ? 'Ustaw nowe hasło'
                          : 'Nie pamiętasz hasła?',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _codeSent
                          ? 'Wpisz sześciocyfrowy kod otrzymany e-mailem i ustaw nowe hasło.'
                          : 'Podaj adres e-mail przypisany do konta. Wyślemy Ci kod do zmiany hasła.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),

                    TextFormField(
                      controller: _emailController,
                      enabled: !_codeSent && !_loading,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Adres e-mail',
                        prefixIcon: Icon(Icons.email),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null ||
                            !RegExp(
                              r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                            ).hasMatch(value.trim())) {
                          return 'Podaj poprawny adres e-mail';
                        }
                        return null;
                      },
                    ),

                    if (_codeSent) ...[
                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(
                          labelText: 'Kod z e-maila',
                          prefixIcon: Icon(Icons.pin),
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                        validator: (value) {
                          if (value == null ||
                              !RegExp(r'^\d{6}$').hasMatch(value)) {
                            return 'Wpisz poprawny kod 6-cyfrowy';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _passwordController,
                        obscureText: _hidePassword,

                        onChanged: (wartosc) {
                            setState(() {});
                        },

                        decoration: InputDecoration(
                            labelText: 'Nowe hasło (min. 8 znaków)',
                            prefixIcon: const Icon(Icons.lock),
                            border: const OutlineInputBorder(),

                            suffixIcon: IconButton(
                            onPressed: () {
                                setState(() {
                                _hidePassword = !_hidePassword;
                                });
                            },
                            icon: Icon(
                                _hidePassword
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                            ),
                            ),
                        ),

                        validator: (value) {
                            if (value == null || value.length < 8) {
                            return 'Hasło musi mieć minimum 8 znaków';
                            }

                            if (value.length > 72) {
                            return 'Hasło jest za długie';
                            }

                            if (_ocenSileHasla(value) < 4) {
                            return 'Hasło musi spełniać minimum 4 z 5 wymagań';
                            }

                            return null;
                        },
                      ),
                      _wskaznikSilyHasla(),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _hidePassword,
                        decoration: const InputDecoration(
                          labelText: 'Powtórz nowe hasło',
                          prefixIcon: Icon(Icons.lock_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value != _passwordController.text) {
                            return 'Hasła nie są takie same';
                          }
                          return null;
                        },
                      ),
                    ],

                    const SizedBox(height: 24),

                    FilledButton(
                      onPressed: _loading
                          ? null
                          : (_codeSent
                              ? _resetPassword
                              : _sendCode),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: _loading
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _codeSent
                                    ? 'ZMIEŃ HASŁO'
                                    : 'WYŚLIJ KOD',
                              ),
                      ),
                    ),

                    if (_codeSent) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () {
                                setState(() {
                                  _codeSent = false;
                                  _codeController.clear();
                                  _passwordController.clear();
                                  _confirmPasswordController.clear();
                                });
                              },
                        child: const Text(
                          'Zmień adres e-mail',
                        ),
                      ),
                    ],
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
