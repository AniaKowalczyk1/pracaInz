import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'notification_service.dart';

class VerifyEmailScreen extends StatefulWidget {
  final String email;
  final bool codeAlreadySent;

  const VerifyEmailScreen({
    super.key,
    required this.email,
    this.codeAlreadySent = false,
  });

  @override
  State<VerifyEmailScreen> createState() =>
      _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _codeController = TextEditingController();

  bool _loading = false;
  bool _resending = false;

  int _secondsRemaining = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();

    if (widget.codeAlreadySent) {
        _secondsRemaining = 60;
        _startTimer();
    } else {
        _secondsRemaining = 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();

    setState(() {
      _secondsRemaining = 60;
    });

    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        if (_secondsRemaining <= 1) {
          timer.cancel();
          setState(() {
            _secondsRemaining = 0;
          });
        } else {
          setState(() {
            _secondsRemaining--;
          });
        }
      },
    );
  }

  void _showError(Object error) {
    final message = error.toString().replaceFirst(
      'Exception: ',
      '',
    );

    NotificationService.blad(message);
  }


  Future<void> _verify() async {
    final code = _codeController.text.trim();

    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      NotificationService.ostrzezenie(
        'Wpisz poprawny, 6-cyfrowy kod.',
      );
      return;
    }

    setState(() => _loading = true);

    try {
      await AuthService.verifyEmail(
        email: widget.email,
        code: code,
      );

      if (!mounted) return;

      // Wracamy do ekranu logowania.
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _resendCode() async {
    if (_secondsRemaining > 0 || _resending) return;

    setState(() => _resending = true);

    try {
      final result =
          await AuthService.resendVerificationCode(
        email: widget.email,
      );

      if (!mounted) return;

      _codeController.clear();
      _startTimer();

      NotificationService.sukces(
        result['message']?.toString() ??
            'Wysłano nowy kod weryfikacyjny.',
      );
    } catch (e) {
      if (!mounted) return;
      _showError(e);
    } finally {
      if (mounted) {
        setState(() => _resending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weryfikacja e-maila'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 420,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.mark_email_read_outlined,
                    size: 80,
                    color: Colors.green,
                  ),

                  const SizedBox(height: 24),

                  Text(
                    'Potwierdź swój adres e-mail',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme.headlineSmall
                        ?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    'Wysłaliśmy sześciocyfrowy kod '
                    'weryfikacyjny na adres:',
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    widget.email,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),

                  const SizedBox(height: 32),

                  TextField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    style: const TextStyle(
                      fontSize: 28,
                      letterSpacing: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Kod weryfikacyjny',
                      hintText: '000000',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),

                  const SizedBox(height: 24),

                  FilledButton(
                    onPressed: _loading ? null : _verify,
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
                          : const Text('POTWIERDŹ E-MAIL'),
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextButton(
                    onPressed:
                        _secondsRemaining == 0 &&
                                !_resending
                            ? _resendCode
                            : null,
                    child: _resending
                        ? const CircularProgressIndicator()
                        : Text(
                            _secondsRemaining > 0
                                ? 'Wyślij ponownie za '
                                    '$_secondsRemaining s'
                                : 'WYŚLIJ KOD PONOWNIE',
                          ),
                  ),

                  const SizedBox(height: 12),

                  const Text(
                    'Kod jest ważny przez 15 minut. '
                    'Sprawdź również folder spam.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
