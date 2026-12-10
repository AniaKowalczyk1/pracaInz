
import 'package:flutter/material.dart';

enum TypKomunikatu {
  sukces,
  ostrzezenie,
  blad,
  informacja,
}

class NotificationService {
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static void pokaz({
    required String tekst,
    TypKomunikatu typ = TypKomunikatu.informacja,
    Duration czas = const Duration(seconds: 3),
    String? akcja,
    VoidCallback? onAkcja,
  }) {
    final messenger = messengerKey.currentState;

    if (messenger == null) return;

    final konfiguracja = switch (typ) {
      TypKomunikatu.sukces => (
          kolor: Colors.green.shade700,
          ikona: Icons.check_circle_outline,
        ),
      TypKomunikatu.ostrzezenie => (
          kolor: Colors.orange.shade800,
          ikona: Icons.warning_amber_rounded,
        ),
      TypKomunikatu.blad => (
          kolor: Colors.red.shade700,
          ikona: Icons.error_outline,
        ),
      TypKomunikatu.informacja => (
          kolor: Colors.blue.shade700,
          ikona: Icons.info_outline,
        ),
    };

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                konfiguracja.ikona,
                color: Colors.white,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tekst),
              ),
            ],
          ),
          backgroundColor: konfiguracja.kolor,
          duration: czas,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          action: akcja != null && onAkcja != null
              ? SnackBarAction(
                  label: akcja,
                  textColor: Colors.white,
                  onPressed: onAkcja,
                )
              : null,
        ),
      );
  }

  static void sukces(String tekst) {
    pokaz(
      tekst: tekst,
      typ: TypKomunikatu.sukces,
    );
  }

  static void blad(String tekst) {
    pokaz(
      tekst: tekst,
      typ: TypKomunikatu.blad,
    );
  }

  static void ostrzezenie(String tekst) {
    pokaz(
      tekst: tekst,
      typ: TypKomunikatu.ostrzezenie,
    );
  }

  static void informacja(String tekst) {
    pokaz(
      tekst: tekst,
      typ: TypKomunikatu.informacja,
    );
  }
}
