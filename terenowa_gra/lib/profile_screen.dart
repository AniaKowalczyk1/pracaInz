import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'activity_details_screen.dart';
import 'territory_history_screen.dart';

import 'auth_service.dart';
import 'notification_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const String backendUrl = 'http://10.0.2.2:8081';

  Map<String, dynamic>? dashboard;

  // Historia aktywności
  List<Map<String, dynamic>> historiaAktywnosci = [];

  // Historia terytorium
  List<Map<String, dynamic>> historiaTerytorium = [];
  int wszystkieZdobycia = 0;
  int aktywnePola = 0;
  int utraconePola = 0;

  bool loadingTerytorium = false;
  String? bladTerytorium;

  bool loading = true;
  bool uploading = false;

  bool loadingAktywnosci = false;
  bool hasNextAktywnosci = false;

  int stronaAktywnosci = 0;
  static const int rozmiarStronyAktywnosci = 20;

  String? bladAktywnosci;
  String? errorMessage;
  // String? komunikat;
  // bool komunikatBlad = false;

  @override
  void initState() {
    super.initState();

    pobierzDashboard();
    pobierzHistorieAktywnosci(reset: true);  
    pobierzHistorieTerytorium();

  }

  // =====================================================
  // POBIERANIE DASHBOARDU
  // =====================================================

  Future<void> pobierzDashboard() async {
    if (mounted) {
      setState(() {
        loading = true;
        errorMessage = null;
      });
    }

    try {
      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse('$backendUrl/api/profile/dashboard'),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać dashboardu '
          '(HTTP ${response.statusCode})',
        );
      }

      final dane = jsonDecode(response.body);

      if (dane is! Map<String, dynamic>) {
        throw Exception('Nieprawidłowa odpowiedź serwera');
      }

      if (!mounted) return;

      setState(() {
        dashboard = dane;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
        errorMessage = e.toString();
      });
    }
  }

  // =====================================================
  // HISTORIA AKTYWNOŚCI
  // =====================================================

  Future<void> pobierzHistorieAktywnosci({
      bool reset = false,
    }) async {
      if (loadingAktywnosci) return;

      if (!reset && !hasNextAktywnosci) return;

      final int strona = reset ? 0 : stronaAktywnosci + 1;

      if (mounted) {
        setState(() {
          loadingAktywnosci = true;
          bladAktywnosci = null;
        });
      }

      try {
        final response = await AuthService.authorizedRequest(
          request: (token) => http.get(
            Uri.parse(
              '$backendUrl/api/activity-history'
              '?page=$strona'
              '&size=$rozmiarStronyAktywnosci',
            ),
            headers: {
              'Authorization': 'Bearer $token',
            },
          ).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode != 200) {
          throw Exception(
            'Nie udało się pobrać historii aktywności '
            '(HTTP ${response.statusCode})',
          );
        }

        final dane = jsonDecode(response.body);

        if (dane is! Map<String, dynamic>) {
          throw Exception('Nieprawidłowa odpowiedź serwera');
        }

        final items = dane['items'];

        if (items is! List) {
          throw Exception('Brak listy aktywności w odpowiedzi serwera');
        }

        final noweAktywnosci = items
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();

        if (!mounted) return;

        setState(() {
          if (reset) {
            historiaAktywnosci = noweAktywnosci;
          } else {
            historiaAktywnosci.addAll(noweAktywnosci);
          }

          stronaAktywnosci = strona;
          hasNextAktywnosci = dane['hasNext'] == true;

          loadingAktywnosci = false;
        });
      } catch (e) {
        if (!mounted) return;

        setState(() {
          loadingAktywnosci = false;
          bladAktywnosci = e.toString();
        });
      }
  }

  // =====================================================
  // HISTORIA TERYTORIUM
  // =====================================================

  Future<void> pobierzHistorieTerytorium() async {
    if (loadingTerytorium) return;

    if (mounted) {
      setState(() {
        loadingTerytorium = true;
        bladTerytorium = null;
      });
    }

    try {
      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse(
            '$backendUrl/api/activities/territory/history',
          ),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać historii terytorium '
          '(HTTP ${response.statusCode})',
        );
      }

      final dane = jsonDecode(response.body);

      if (dane is! Map<String, dynamic>) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      final history = dane['history'];

      if (history is! List) {
        throw Exception('Brak historii terytorium.');
      }

      final noweWpisy = history
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        historiaTerytorium = noweWpisy;

        wszystkieZdobycia = liczba(dane['totalClaims']);
        aktywnePola = liczba(dane['activeClaims']);
        utraconePola = liczba(dane['lostClaims']);

        loadingTerytorium = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingTerytorium = false;
        bladTerytorium = e.toString();
      });
    }
  }

  // =====================================================
  // POMOCNICZE METODY
  // =====================================================

 
  int liczba(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  String formatDystansu(int metry) {
    if (metry >= 1000) {
      return '${(metry / 1000).toStringAsFixed(2)} km';
    }

    return '$metry m';
  }

  String formatCzasu(int sekundy) {
    final godziny = sekundy ~/ 3600;
    final minuty = (sekundy % 3600) ~/ 60;

    if (godziny > 0) {
      return '${godziny}h ${minuty}min';
    }

    return '$minuty min';
  }

  
  String formatDaty(dynamic value) {
    if (value == null) return 'Brak danych';

    final tekst = value.toString();
    final data = DateTime.tryParse(tekst);

    if (data == null) return 'Błędna data';

    final lokalna = data.toLocal();

    // debugPrint('===== TEST CZASU =====');
    // debugPrint('API: $tekst');
    // debugPrint('Po parsowaniu: ${data.toIso8601String()}');
    // debugPrint('Czy UTC: ${data.isUtc}');
    // debugPrint('Czas lokalny: ${lokalna.toIso8601String()}');
    // debugPrint('Strefa telefonu: ${DateTime.now().timeZoneName}');
    // debugPrint('Offset telefonu: ${DateTime.now().timeZoneOffset}');

    final dzien = lokalna.day.toString().padLeft(2, '0');
    final miesiac = lokalna.month.toString().padLeft(2, '0');
    final rok = lokalna.year;
    final godzina = lokalna.hour.toString().padLeft(2, '0');
    final minuta = lokalna.minute.toString().padLeft(2, '0');

    return '$dzien.$miesiac.$rok, $godzina:$minuta';
  }

  String? get pelnyAvatarUrl {
    final url = dashboard?['profile']?['avatarUrl'] as String?;

    if (url == null || url.isEmpty) return null;

    final uri = Uri.tryParse(url);

    if (uri != null && uri.hasScheme) {
      return url;
    }

    return '$backendUrl${url.startsWith('/') ? '' : '/'}$url';
  }

  // =====================================================
  // ZMIANA AVATARA
  // =====================================================

  Future<void> wybierzAvatar() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
      maxHeight: 1024,
    );

    if (image == null || !mounted) return;

    setState(() => uploading = true);

    try {
      final rozszerzenie = p.extension(image.path).toLowerCase();

      final MediaType typMime;

      switch (rozszerzenie) {
        case '.jpg':
        case '.jpeg':
          typMime = MediaType('image', 'jpeg');
          break;
        case '.png':
          typMime = MediaType('image', 'png');
          break;
        case '.webp':
          typMime = MediaType('image', 'webp');
          break;
        default:
          throw Exception(
            'Nieobsługiwany format zdjęcia: $rozszerzenie',
          );
      }

      final response = await AuthService.authorizedRequest(
        request: (token) async {
          // Nowa instancja MultipartRequest dla każdej próby.
          final request = http.MultipartRequest(
            'POST',
            Uri.parse('$backendUrl/api/profile/me/avatar'),
          );

          request.headers['Authorization'] = 'Bearer $token';

          request.files.add(
            await http.MultipartFile.fromPath(
              'file',
              image.path,
              contentType: typMime,
            ),
          );

          final streamedResponse = await request.send().timeout(
            const Duration(seconds: 30),
          );

          return http.Response.fromStream(streamedResponse);
        },
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się zapisać zdjęcia '
          '(HTTP ${response.statusCode})',
        );
      }

      final dane = jsonDecode(response.body);
      final nowyUrl = dane['avatarUrl'] as String;

      if (!mounted) return;

      final uri = Uri.parse(nowyUrl);

      final pelnyUrl = uri.hasScheme
          ? uri
          : Uri.parse(
              '$backendUrl${nowyUrl.startsWith('/') ? '' : '/'}$nowyUrl',
            );

      final urlZCacheBustingiem = pelnyUrl.replace(
        queryParameters: {
          ...pelnyUrl.queryParameters,
          'v': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      ).toString();

      setState(() {
        dashboard!['profile']['avatarUrl'] = urlZCacheBustingiem;
      });

      NotificationService.sukces('Avatar został zmieniony.');
    } catch (e) {
        if (!mounted) return;

        final tekst = e.toString().replaceFirst(
          'Exception: ',
          '',
        );

        NotificationService.blad(
          'Błąd wysyłania zdjęcia: $tekst',
        );
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
    }
  }
  
  // =====================================================
  // EDYCJA PROFILU
  // =====================================================

  Future<void> zmienNazweUzytkownika() async {
    String nowaNazwa =
        dashboard?['profile']?['username']?.toString() ?? '';

    final wynik = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        bool zapisywanie = false;
        String? bladDialogu;

        return StatefulBuilder(
          builder: (context, ustawDialog) => AlertDialog(
            title: const Text('Zmień nazwę użytkownika'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: nowaNazwa,
                  autofocus: true,
                  maxLength: 50,
                  onChanged: (value) {
                    nowaNazwa = value.trim();
                    if (bladDialogu != null) {
                      ustawDialog(() => bladDialogu = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Nowa nazwa użytkownika',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (bladDialogu != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    bladDialogu!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
                if (zapisywanie) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: zapisywanie
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                onPressed: zapisywanie
                    ? null
                    : () async {
                        if (nowaNazwa.isEmpty) {
                          ustawDialog(() {
                            bladDialogu = 'Wpisz nazwę użytkownika.';
                          });
                          return;
                        }

                        ustawDialog(() {
                          zapisywanie = true;
                          bladDialogu = null;
                        });

                        try {
                          final response =
                              await AuthService.authorizedRequest(
                            request: (token) => http.patch(
                              Uri.parse(
                                  '$backendUrl/api/users/me/username'),
                              headers: {
                                'Authorization': 'Bearer $token',
                                'Content-Type': 'application/json',
                              },
                              body: jsonEncode({'username': nowaNazwa}),
                            ).timeout(const Duration(seconds: 15)),
                          );

                          if (response.statusCode != 200) {
                            String message =
                                'Nie udało się zmienić nazwy użytkownika.';
                            try {
                              final data = jsonDecode(response.body);
                              if (data is Map) {
                                message =
                                    data['message']?.toString() ?? message;
                              }
                            } catch (_) {}
                            throw Exception(message);
                          }

                          final data = jsonDecode(response.body);
                          final zapisanaNazwa =
                              data['username']?.toString() ?? nowaNazwa;

                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, zapisanaNazwa);
                          }
                        } catch (e) {
                          if (!dialogContext.mounted) return;
                          ustawDialog(() {
                            zapisywanie = false;
                            bladDialogu = e
                                .toString()
                                .replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: const Text('Zapisz'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || wynik == null) return;

    setState(() {
      dashboard!['profile']['username'] = wynik;
    });
    NotificationService.sukces(
      'Nazwa użytkownika została zmieniona.',
    );
  }

  Future<void> zmienEmail() async {
    String nowyEmail =
        dashboard?['profile']?['email']?.toString() ?? '';

    final wynik = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        bool zapisywanie = false;
        String? bladDialogu;

        return StatefulBuilder(
          builder: (context, ustawDialog) => AlertDialog(
            title: const Text('Zmień adres e-mail'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: nowyEmail,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  maxLength: 255,
                  onChanged: (value) {
                    nowyEmail = value.trim();
                    if (bladDialogu != null) {
                      ustawDialog(() => bladDialogu = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Nowy adres e-mail',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (bladDialogu != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    bladDialogu!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ],
                if (zapisywanie) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: zapisywanie
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                onPressed: zapisywanie
                    ? null
                    : () async {
                        if (nowyEmail.isEmpty) {
                          ustawDialog(() {
                            bladDialogu = 'Wpisz adres e-mail.';
                          });
                          return;
                        }

                        final emailRegex =
                            RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

                        if (!emailRegex.hasMatch(nowyEmail)) {
                          ustawDialog(() {
                            bladDialogu = 'Podaj prawidłowy adres e-mail.';
                          });
                          return;
                        }

                        ustawDialog(() {
                          zapisywanie = true;
                          bladDialogu = null;
                        });

                        try {
                          final response =
                              await AuthService.authorizedRequest(
                            request: (token) => http.patch(
                              Uri.parse('$backendUrl/api/users/me/email'),
                              headers: {
                                'Authorization': 'Bearer $token',
                                'Content-Type': 'application/json',
                              },
                              body: jsonEncode({'email': nowyEmail}),
                            ).timeout(const Duration(seconds: 15)),
                          );

                          if (response.statusCode != 200) {
                            String message =
                                'Nie udało się zmienić adresu e-mail.';
                            try {
                              final data = jsonDecode(response.body);
                              if (data is Map) {
                                message =
                                    data['message']?.toString() ?? message;
                              }
                            } catch (_) {}
                            throw Exception(message);
                          }

                          final data = jsonDecode(response.body);
                          final zapisanyEmail =
                              data['email']?.toString() ?? nowyEmail;

                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, zapisanyEmail);
                          }
                        } catch (e) {
                          if (!dialogContext.mounted) return;

                          String komunikatBledu = e
                              .toString()
                              .replaceFirst('Exception: ', '');

                          // Nieprawidłowy format adresu e-mail
                          if (komunikatBledu.toLowerCase().contains('prawidłowy adres e-mail') ||
                              komunikatBledu.toLowerCase().contains('email')) {
                            komunikatBledu = 'Podaj prawidłowy adres e-mail.';
                          }

                          ustawDialog(() {
                            zapisywanie = false;
                            bladDialogu = komunikatBledu;
                          });
                        }
                      },
                child: const Text('Zapisz'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || wynik == null) return;

    setState(() {
      dashboard!['profile']['email'] = wynik;
    });
    NotificationService.sukces(
      'Adres e-mail został zmieniony.',
    );
  }

  int ocenSileHasla(String haslo) {
    int wynik = 0;

    if (haslo.length >= 8) wynik++;
    if (RegExp(r'[A-Z]').hasMatch(haslo)) wynik++;
    if (RegExp(r'[a-z]').hasMatch(haslo)) wynik++;
    if (RegExp(r'[0-9]').hasMatch(haslo)) wynik++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(haslo)) wynik++;

    return wynik;
  }

  Color kolorSilyHasla(int wynik) {
    if (wynik <= 2) return Colors.red;
    if (wynik == 3) return Colors.orange;
    if (wynik == 4) return Colors.lightGreen;
    return Colors.green;
  }

  String opisSilyHasla(int wynik) {
    if (wynik == 0) return 'Nie wpisano hasła';
    if (wynik <= 2) return 'Słabe hasło';
    if (wynik == 3) return 'Średnie hasło';
    if (wynik == 4) return 'Silne hasło';
    return 'Bardzo silne hasło';
  }

  Widget _wymaganieHasla(String tekst, bool spelnione) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Icon(
              spelnione ? Icons.check_circle : Icons.circle_outlined,
              key: ValueKey(spelnione),
              size: 17,
              color: spelnione ? Colors.green : Colors.grey,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            tekst,
            style: TextStyle(
              fontSize: 12,
              color: spelnione ? Colors.green : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }



  Future<void> zmienHaslo() async {
    String aktualneHaslo = '';
    String noweHaslo = '';
    String powtorzoneHaslo = '';

    bool pokazAktualneHaslo = false;
    bool pokazNoweHaslo = false;
    bool pokazPowtorzoneHaslo = false;

    final wynik = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        bool zapisywanie = false;
        String? bladDialogu;

        return StatefulBuilder(
          builder: (context, ustawDialog) => AlertDialog(
            title: const Text('Zmień hasło'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    obscureText: !pokazAktualneHaslo,
                    onChanged: (value) => aktualneHaslo = value,
                    decoration: InputDecoration(
                      labelText: 'Aktualne hasło',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          pokazAktualneHaslo
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () {
                          ustawDialog(() {
                            pokazAktualneHaslo = !pokazAktualneHaslo;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    obscureText: !pokazNoweHaslo,
                    onChanged: (value) {
                      noweHaslo = value;
                      ustawDialog(() {});
                    },
                    decoration: InputDecoration(
                      labelText: 'Nowe hasło',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          pokazNoweHaslo
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () {
                          ustawDialog(() {
                            pokazNoweHaslo = !pokazNoweHaslo;
                          });
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Builder(
                    builder: (context) {
                      final sila = ocenSileHasla(noweHaslo);
                      final kolor = kolorSilyHasla(sila);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Siła hasła',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                child: Text(
                                  opisSilyHasla(sila),
                                  key: ValueKey(sila),
                                  style: TextStyle(
                                    color: kolor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 8),

                          Row(
                            children: List.generate(5, (index) {
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 350),
                                    curve: Curves.easeInOut,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: index < sila
                                          ? kolor
                                          : Colors.grey.withOpacity(0.25),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),

                          const SizedBox(height: 12),

                          _wymaganieHasla(
                            'Minimum 8 znaków',
                            noweHaslo.length >= 8,
                          ),
                          _wymaganieHasla(
                            'Wielka litera',
                            RegExp(r'[A-Z]').hasMatch(noweHaslo),
                          ),
                          _wymaganieHasla(
                            'Mała litera',
                            RegExp(r'[a-z]').hasMatch(noweHaslo),
                          ),
                          _wymaganieHasla(
                            'Cyfra',
                            RegExp(r'[0-9]').hasMatch(noweHaslo),
                          ),
                          _wymaganieHasla(
                            'Znak specjalny (!@#\$%)',
                            RegExp(r'[^A-Za-z0-9]').hasMatch(noweHaslo),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    obscureText: !pokazPowtorzoneHaslo,
                    onChanged: (value) => powtorzoneHaslo = value,
                    decoration: InputDecoration(
                      labelText: 'Powtórz nowe hasło',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          pokazPowtorzoneHaslo
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () {
                          ustawDialog(() {
                            pokazPowtorzoneHaslo = !pokazPowtorzoneHaslo;
                          });
                        },
                      ),
                    ),
                  ),
                  if (bladDialogu != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      bladDialogu!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                  if (zapisywanie) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: zapisywanie
                    ? null
                    : () => Navigator.pop(dialogContext, false),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                onPressed: zapisywanie
                    ? null
                    : () async {
                        String? blad;
                        if (aktualneHaslo.isEmpty ||
                            noweHaslo.isEmpty ||
                            powtorzoneHaslo.isEmpty) {
                          blad = 'Wypełnij wszystkie pola.';
                        } else if (ocenSileHasla(noweHaslo) < 4) {
                          blad = 'Hasło jest za słabe. Spełnij przynajmniej 4 z 5 wymagań.';
                        } else if (noweHaslo != powtorzoneHaslo) {
                          blad = 'Nowe hasła nie są identyczne.';
                        }

                        if (blad != null) {
                          ustawDialog(() => bladDialogu = blad);
                          return;
                        }

                        ustawDialog(() {
                          zapisywanie = true;
                          bladDialogu = null;
                        });

                        try {
                          final response =
                              await AuthService.authorizedRequest(
                            request: (token) => http.put(
                              Uri.parse('$backendUrl/api/users/me/password'),
                              headers: {
                                'Authorization': 'Bearer $token',
                                'Content-Type': 'application/json',
                              },
                              body: jsonEncode({
                                'currentPassword': aktualneHaslo,
                                'newPassword': noweHaslo,
                                'confirmPassword': powtorzoneHaslo,
                              }),
                            ).timeout(const Duration(seconds: 15)),
                          );

                          if (response.statusCode != 200) {
                            String message = 'Nie udało się zmienić hasła.';
                            try {
                              final data = jsonDecode(response.body);
                              if (data is Map) {
                                message = data['message']?.toString() ??
                                    data['error']?.toString() ??
                                    message;
                              }
                            } catch (_) {}
                            throw Exception(message);
                          }

                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, true);
                          }
                        } catch (e) {
                          if (!dialogContext.mounted) return;
                          ustawDialog(() {
                            zapisywanie = false;
                            bladDialogu = e
                                .toString()
                                .replaceFirst('Exception: ', '');
                          });
                        }
                      },
                child: const Text('Zmień hasło'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || wynik != true) return;
    NotificationService.sukces(
      'Hasło zostało zmienione.',
    );
  }

  // =====================================================
  // WIDGETY POMOCNICZE
  // =====================================================

  Widget sekcjaTytul(String tytul, {IconData? ikona}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 8),
      child: Row(
        children: [
          if (ikona != null) ...[
            Icon(ikona, size: 21),
            const SizedBox(width: 8),
          ],
          Text(
            tytul,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget kartaStatystyki({
    required IconData ikona,
    required String tytul,
    required String wartosc,
    required Color kolor,
  }) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(ikona, color: kolor, size: 23),
            const SizedBox(height: 7),
            Text(
              wartosc,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tytul,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget kartaRankingu({
    required String tytul,
    required String pozycja,
    required IconData ikona,
  }) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        child: Column(
          children: [
            Icon(ikona, size: 28),
            const SizedBox(height: 10),
            Text(
              pozycja,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              tytul,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget ostatniaAktywnosc(Map<String, dynamic>? aktywnosc) {
    if (aktywnosc == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(Icons.directions_walk, size: 35),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Nie masz jeszcze żadnych aktywności.',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    
    final dystans = liczba(aktywnosc['distanceMeters']);
    final czas = liczba(aktywnosc['durationSeconds']);
    final punkty = liczba(aktywnosc['points']);

    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.directions_run,
                  size: 30,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Ostatnia aktywność',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              formatDaty(aktywnosc['startTime']),
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
              ),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _parametrAktywnosci(
                  Icons.straighten,
                  formatDystansu(dystans),
                  'Dystans',
                ),
                _parametrAktywnosci(
                  Icons.timer_outlined,
                  formatCzasu(czas),
                  'Czas',
                ),
                _parametrAktywnosci(
                  Icons.stars,
                  '$punkty',
                  'Punkty',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  // =====================================================
  // KARTA POJEDYNCZEJ AKTYWNOŚCI
  // =====================================================
  Widget kartaHistoriiAktywnosci(
    Map<String, dynamic> aktywnosc,
  ) {
    final id = aktywnosc['id'];
    final activityId = int.tryParse(id.toString());

    final dystans = liczba(aktywnosc['distanceMeters']);
    final czas = liczba(aktywnosc['durationSeconds']);
    final punkty = liczba(aktywnosc['points']);

    final data = aktywnosc['startTime'];
    //final status = aktywnosc['status']?.toString() ?? '';

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: activityId == null
            ? null
            : () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ActivityDetailsScreen(
                      activityId: activityId,
                    ),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    child: Icon(Icons.directions_run),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Wyprawa',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          formatDaty(data),
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                ],
              ),
              const Divider(height: 25),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _parametrAktywnosci(
                    Icons.straighten,
                    formatDystansu(dystans),
                    'Dystans',
                  ),
                  _parametrAktywnosci(
                    Icons.timer_outlined,
                    formatCzasu(czas),
                    'Czas',
                  ),
                  _parametrAktywnosci(
                    Icons.stars,
                    punkty.toString(),
                    'Punkty',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Zobacz trasę i zdobyte tereny  →',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


    // =====================================================
    // SEKCJA HISTORII AKTYWNOŚCI
    // =====================================================

    Widget sekcjaHistoriiAktywnosci() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sekcjaTytul(
            'Historia aktywności',
            ikona: Icons.history,
          ),

          if (historiaAktywnosci.isEmpty &&
              loadingAktywnosci)
            const Padding(
              padding: EdgeInsets.all(25),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )

          else if (historiaAktywnosci.isEmpty &&
              bladAktywnosci != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 35,
                      color: Colors.red,
                    ),

                    const SizedBox(height: 10),

                    Text(
                      bladAktywnosci!,
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 12),

                    FilledButton.icon(
                      onPressed: () {
                        pobierzHistorieAktywnosci(reset: true);
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Spróbuj ponownie'),
                    ),
                  ],
                ),
              ),
            )

          else if (historiaAktywnosci.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.directions_walk,
                      size: 40,
                      color: Colors.grey.shade500,
                    ),

                    const SizedBox(height: 10),

                    const Text(
                      'Nie masz jeszcze żadnych aktywności.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )

          else ...[
            ...historiaAktywnosci.map(
              (aktywnosc) => kartaHistoriiAktywnosci(aktywnosc),
            ),

            if (bladAktywnosci != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  bladAktywnosci!,
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
              ),

            if (hasNextAktywnosci)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: OutlinedButton.icon(
                  onPressed: loadingAktywnosci
                      ? null
                      : () {
                          pobierzHistorieAktywnosci();
                        },
                  icon: loadingAktywnosci
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.expand_more),
                  label: Text(
                    loadingAktywnosci
                        ? 'Ładowanie...'
                        : 'Pokaż więcej aktywności',
                  ),
                ),
              ),
          ],
        ],
      );
    }

  // =====================================================
  // HISTORIA TERYTORIUM
  // =====================================================
  Widget kafelekTerytorium({
    required IconData ikona,
    required String tytul,
    required int wartosc,
    required Color kolor,
    required List<Map<String, dynamic>> wpisy,
  }) {
    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TerritoryHistoryScreen(
                title: tytul,
                wpisy: wpisy,
              ),
            ),
          );
        },
        child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 5,
              vertical: 6,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikona, color: kolor, size: 23),
              const SizedBox(height: 4),
              Text(
                wartosc.toString(),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                tytul,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 3),
              Icon(
                Icons.arrow_forward_ios,
                size: 13,
                color: Colors.grey.shade500,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget sekcjaHistoriiTerytorium() {
    final aktualne = historiaTerytorium
        .where((wpis) => wpis['active'] == true)
        .toList();

    final utracone = historiaTerytorium
        .where((wpis) => wpis['active'] != true)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sekcjaTytul(
          'Historia terytorium',
          ikona: Icons.hexagon,
        ),

        if (loadingTerytorium && historiaTerytorium.isEmpty)
          const Padding(
            padding: EdgeInsets.all(25),
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )

        else if (bladTerytorium != null &&
            historiaTerytorium.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: Colors.red,
                    size: 35,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    bladTerytorium!,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: pobierzHistorieTerytorium,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Spróbuj ponownie'),
                  ),
                ],
              ),
            ),
          )

        else ...[
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 0.65,
            children: [
              kafelekTerytorium(
                ikona: Icons.hexagon,
                tytul: 'Wszystkie zdobycia',
                wartosc: wszystkieZdobycia,
                kolor: Colors.deepPurple,
                wpisy: historiaTerytorium,
              ),
              kafelekTerytorium(
                ikona: Icons.check_circle,
                tytul: 'Aktualne pola',
                wartosc: aktywnePola,
                kolor: Colors.green,
                wpisy: aktualne,
              ),
              kafelekTerytorium(
                ikona: Icons.flag,
                tytul: 'Utracone pola',
                wartosc: utraconePola,
                kolor: Colors.orange,
                wpisy: utracone,
              ),
            ],
          ),

          if (bladTerytorium != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                bladTerytorium!,
                style: const TextStyle(color: Colors.red),
              ),
            ),

          // Align(
          //   alignment: Alignment.centerRight,
          //   child: TextButton.icon(
          //     onPressed: loadingTerytorium
          //         ? null
          //         : pobierzHistorieTerytorium,
          //     icon: const Icon(Icons.refresh),
          //     label: const Text('Odśwież'),
          //   ),
          // ),
        ],
      ],
    );
  }


  Widget _parametrAktywnosci(
    IconData ikona,
    String wartosc,
    String opis,
  ) {
    return Column(
      children: [
        Icon(ikona, size: 21),
        const SizedBox(height: 6),
        Text(
          wartosc,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          opis,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  // =====================================================
  // EKRAN
  // =====================================================

  @override
  Widget build(BuildContext context) {
    if (loading && dashboard == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (dashboard == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mój profil')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Nie udało się pobrać danych profilu.',
                  textAlign: TextAlign.center,
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: pobierzDashboard,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Spróbuj ponownie'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Future<void> odswiezProfil() async {
      await Future.wait([
        pobierzDashboard(),
        pobierzHistorieAktywnosci(reset: true),
         pobierzHistorieTerytorium(),
      ]);
    }

    final profil = dashboard!['profile'] as Map<String, dynamic>? ?? {};
    final statystyki =
        dashboard!['statistics'] as Map<String, dynamic>? ?? {};
    final ranking =
        dashboard!['ranking'] as Map<String, dynamic>? ?? {};
    final aktywnosc =
        dashboard!['lastActivity'] as Map<String, dynamic>?;

    final punkty = liczba(statystyki['totalPoints']);
    final dystans = liczba(statystyki['totalDistanceMeters']);
    final aktywnosci = liczba(statystyki['activitiesCount']);
    final tereny = liczba(statystyki['territoriesOwned']);

    final pozycjaOgolem = ranking['overallPosition'];
    final pozycjaTygodniowo = ranking['weeklyPosition'];
    final pozycjaZnajomiOgolem = ranking['friendsOverallPosition'];
    final pozycjaZnajomiTygodniowo = ranking['friendsWeeklyPosition'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mój profil'),
        actions: [
          IconButton(
            tooltip: 'Odśwież',
            onPressed: loading ? null : pobierzDashboard,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: odswiezProfil,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
           
            // PROFIL GRACZA

            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 53,
                          backgroundColor:
                              Theme.of(context).colorScheme.surfaceContainerHighest,
                          backgroundImage: pelnyAvatarUrl == null
                              ? null
                              : NetworkImage(pelnyAvatarUrl!),
                          child: pelnyAvatarUrl == null
                              ? const Icon(Icons.person, size: 55)
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: CircleAvatar(
                            radius: 19,
                            child: uploading
                                ? const Padding(
                                    padding: EdgeInsets.all(9),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : IconButton(
                                    padding: EdgeInsets.zero,
                                    iconSize: 19,
                                    onPressed: wybierzAvatar,
                                    icon: const Icon(Icons.camera_alt),
                                  ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      profil['username']?.toString() ?? 'Użytkownik',
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 5),
                    // Text(
                    //   'ID gracza: ${profil['id'] ?? '-'}',
                    //   style: TextStyle(
                    //     color: Colors.grey.shade600,
                    //     fontSize: 12,
                    //   ),
                    // ),
                    // const SizedBox(height: 5),
                    // ADRES E-MAIL
                    Text(
                      profil['email']?.toString() ?? '',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 14),

                    // PRZYCISKI EDYCJI
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 2.5,
                      children: [
                        ElevatedButton.icon(
                          onPressed: zmienNazweUzytkownika,
                          icon: const Icon(Icons.person_outline),
                          label: const Text('Zmień nazwę'),
                        ),
                        ElevatedButton.icon(
                          onPressed: zmienEmail,
                          icon: const Icon(Icons.email_outlined),
                          label: const Text('Zmień e-mail'),
                        ),
                        ElevatedButton.icon(
                          onPressed: zmienHaslo,
                          icon: const Icon(Icons.lock_outline),
                          label: const Text('Zmień hasło'),
                        ),
                        ElevatedButton.icon(
                          onPressed: wybierzAvatar,
                          icon: const Icon(Icons.image_outlined),
                          label: const Text('Zmień avatar'),
                        ),
                      ],
                    )
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // STATYSTYKI

            sekcjaTytul(
              'Moje statystyki',
              ikona: Icons.bar_chart,
            ),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.45,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                kartaStatystyki(
                  ikona: Icons.stars,
                  tytul: 'Zdobyte punkty',
                  wartosc: punkty.toString(),
                  kolor: Colors.amber.shade700,
                ),
                kartaStatystyki(
                  ikona: Icons.route,
                  tytul: 'Przebyty dystans',
                  wartosc: formatDystansu(dystans),
                  kolor: Colors.blue,
                ),
                kartaStatystyki(
                  ikona: Icons.directions_run,
                  tytul: 'Aktywności',
                  wartosc: aktywnosci.toString(),
                  kolor: Colors.green,
                ),
                kartaStatystyki(
                  ikona: Icons.hexagon,
                  tytul: 'Zdobyte tereny',
                  wartosc: tereny.toString(),
                  kolor: Colors.deepPurple,
                ),
              ],
            ),

            const SizedBox(height: 20),

            // HISTORIA TERYTORIUM
            sekcjaHistoriiTerytorium(),
            const SizedBox(height: 20),

            // RANKING

            sekcjaTytul(
              'Moje miejsca w rankingach',
              ikona: Icons.emoji_events,
            ),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                kartaRankingu(
                  tytul: 'Ogólny',
                  pozycja: pozycjaOgolem == null
                      ? '-'
                      : '#$pozycjaOgolem',
                  ikona: Icons.emoji_events,
                ),
                kartaRankingu(
                  tytul: 'Tygodniowy',
                  pozycja: pozycjaTygodniowo == null
                      ? '-'
                      : '#$pozycjaTygodniowo',
                  ikona: Icons.calendar_today,
                ),
                kartaRankingu(
                  tytul: 'Znajomi – ogólny',
                  pozycja: pozycjaZnajomiOgolem == null
                      ? '-'
                      : '#$pozycjaZnajomiOgolem',
                  ikona: Icons.people,
                ),
                kartaRankingu(
                  tytul: 'Znajomi – tygodniowy',
                  pozycja: pozycjaZnajomiTygodniowo == null
                      ? '-'
                      : '#$pozycjaZnajomiTygodniowo',
                  ikona: Icons.group,
                ),
              ],
            ),

            const SizedBox(height: 20),

            // OSTATNIA AKTYWNOŚĆ

            sekcjaTytul(
              'Ostatnia aktywność',
              ikona: Icons.history,
            ),

            ostatniaAktywnosc(aktywnosc),

            const SizedBox(height: 20),

            // HISTORIA WSZYSTKICH AKTYWNOŚCI

            sekcjaHistoriiAktywnosci(),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
