import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;


import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';


import 'login_screen.dart';
import 'auth_service.dart';
import 'friends_screen.dart';
import 'ranking_screen.dart';
import 'profile_screen.dart';
import 'notification_service.dart';

void main() {
  runApp(const TerenowaGra());
}

class TerenowaGra extends StatelessWidget {
  const TerenowaGra({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: NotificationService.messengerKey,
      title: 'Terenowa Gra',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const StartAplikacji(),
    );
  }
}

// =====================================================
// LOKALNY ZAPIS OCZEKUJĄCEJ AKTYWNOŚCI
// =====================================================

class LokalnyZapisAktywnosci {
  static Future<File> _plik() async {
    final katalog = await getApplicationDocumentsDirectory();
    return File('${katalog.path}/pending_activity.json');
  }

  static Future<void> zapisz(Map<String, dynamic> dane) async {
    final plik = await _plik();
    final plikTymczasowy = File('${plik.path}.tmp');

    final json = jsonEncode(dane);

    // Najpierw zapisujemy kompletny JSON do pliku tymczasowego.
    await plikTymczasowy.writeAsString(
      json,
      flush: true,
    );

    // Dopiero po udanym zapisie podmieniamy właściwy plik.
    await plikTymczasowy.rename(plik.path);

    // Weryfikujemy, czy plik istnieje i zawiera dane.
    if (!await plik.exists()) {
      throw Exception('Nie udało się utworzyć pliku aktywności.');
    }

    final zapisaneDane = await plik.readAsString();

    if (zapisaneDane != json) {
      throw Exception('Weryfikacja lokalnego zapisu nie powiodła się.');
    }
  }

  static Future<Map<String, dynamic>?> odczytaj() async {
    final plik = await _plik();

    if (!await plik.exists()) {
      return null;
    }

    try {
      final tekst = await plik.readAsString();

      if (tekst.trim().isEmpty) {
        return null;
      }

      return Map<String, dynamic>.from(
        jsonDecode(tekst) as Map,
      );
    } catch (blad) {
      debugPrint('Nie udało się odczytać lokalnej aktywności: $blad');
      return null;
    }
  }

  static Future<void> usun() async {
    final plik = await _plik();

    if (await plik.exists()) {
      await plik.delete();
    }
  }
}

// =====================================================
// START APLIKACJI
// =====================================================

class StartAplikacji extends StatefulWidget {
  const StartAplikacji({super.key});

  @override
  State<StartAplikacji> createState() => _StartAplikacjiState();
}

class _StartAplikacjiState extends State<StartAplikacji> {
  bool _zalogowany = false;
  bool _sprawdzanieSesji = true;

  @override
  void initState() {
    super.initState();
    _sprawdzSesje();
  }

  Future<void> _sprawdzSesje() async {
    try {
      final sesjaAktywna = await AuthService.przywrocSesje();

      if (!mounted) return;

      setState(() {
        _zalogowany = sesjaAktywna;
        _sprawdzanieSesji = false;
      });
    } catch (blad) {
      debugPrint('Nie udało się sprawdzić sesji: $blad');

      if (!mounted) return;

      setState(() {
        _zalogowany = false;
        _sprawdzanieSesji = false;
      });
    }
  }

  Future<void> _wyloguj() async {
    try {
      await AuthService.logout();
    } catch (blad) {
      debugPrint('Błąd wylogowania: $blad');
      await AuthService.clearTokens();
    }

    if (!mounted) return;

    setState(() {
      _zalogowany = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_sprawdzanieSesji) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_zalogowany) {
      return LoginScreen(
        onLoginSuccess: () {
          if (!mounted) return;
          setState(() => _zalogowany = true);
        },
      );
    }

    return EkranAktywnosci(onLogout: _wyloguj);
  }
}

// =====================================================
// EKRAN AKTYWNOŚCI
// =====================================================

class EkranAktywnosci extends StatefulWidget {
  final Future<void> Function() onLogout;

  const EkranAktywnosci({
    super.key,
    required this.onLogout,
  });

  @override
  State<EkranAktywnosci> createState() => _EkranAktywnosciState();
}

class _EkranAktywnosciState extends State<EkranAktywnosci> {
  static const String api = 'http://10.0.2.2:8081/api';

  int wybranaZakladka = 0;

  bool mapaGotowa = false;
  bool sledzLokalizacje = true;
  bool aktywnoscTrwa = false;
  bool zapisAktywnosciTrwa = false;
  bool odtwarzanieLokalnegoZapisu = true;

  String? clientRequestIdAktywnosci;

  LatLng? mojaPozycja;

  final List<LatLng> trasa = [];
  final List<Map<String, dynamic>> punktyGPS = [];

  List<String> zdobyteKomorkiH3 = [];
  List<Map<String, dynamic>> siatkaH3 = [];
  List<Map<String, dynamic>> znajomi = [];

  Set<int> znajomiUserIds = {};

  Map<int, String> nazwyZnajomych = {};

  int? aktualnyUserId;

  final MapController kontrolerMapy = MapController();

  Timer? timerSiatkiH3;
  Timer? zegar;
  Timer? timerKontroliGPS;

  // Brak nowych odczytów GPS przez 20 sekund oznacza utratę sygnału.
  // distanceFilter=0 pozwala otrzymywać również odczyty podczas postoju.
  DateTime? ostatniOdczytGPS;
  bool gpsUtracony = false;
  bool oczekiwanieNaPierwszyGPS = false;
  bool sprawdzanieGPS = false;

  bool pobieranieSiatkiH3 = false;
  bool ponowPobranieSiatkiH3 = false;

  StreamSubscription<Position>? subskrypcjaGPS;

  double dystans = 0.0;
  // Każda lista to osobny odcinek trasy GPS.
  final List<List<LatLng>> odcinkiTrasy = [];
  DateTime? czasStartu;
  int czasTrwania = 0;

  // Dane niedokończonej aktywności.
  Map<String, dynamic>? oczekujacaAktywnosc;

  // Kolejka zapisu pliku zapobiega równoczesnemu nadpisywaniu danych.
  Future<void> kolejkaZapisu = Future<void>.value();

  bool get jestNiezapisanaAktywnosc =>
      oczekujacaAktywnosc != null;

  @override
  void initState() {
    super.initState();

    _odtworzLokalnaAktywnosc();
    pobierzLokalizacje();
    pobierzZdobytePolaH3();
    pobierzZnajomych();
    pobierzAktualnegoUzytkownika();
  }

  Future<void> pobierzAktualnegoUzytkownika() async {
    final id = await AuthService.getCurrentUserId();

    if (!mounted) return;

    if (id == null) {
      debugPrint('Nie udało się ustalić ID zalogowanego użytkownika.');
      return;
    }

    setState(() {
      aktualnyUserId = id;
    });

    debugPrint('ID zalogowanego użytkownika: $id');
  }

  Future<List<Map<String, dynamic>>> pobierzGeometrieZnajomego(
    int userId,
  ) async {
    final uri = Uri.parse(
      '$api/activities/territory/user/$userId/geometry',
    );

    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 20)),
      );

      if (odpowiedz.statusCode != 200) {
        debugPrint(
          'Błąd pobierania terytorium znajomego: '
          'HTTP ${odpowiedz.statusCode}',
        );
        return [];
      }

      final dane = jsonDecode(odpowiedz.body)
          as Map<String, dynamic>;

      final komorki = (dane['cells'] as List<dynamic>? ?? []);

      return komorki
          .map((element) => Map<String, dynamic>.from(element as Map))
          .toList();
    } catch (blad) {
      debugPrint(
        'Nie udało się pobrać terytorium znajomego: $blad',
      );
      return [];
    }
  }

  List<List<Map<String, dynamic>>> podzielNaSkupiska(
    List<Map<String, dynamic>> komorki,
  ) {
    String kluczPunktu(dynamic punkt) {
      final wsp = punkt as List;

      return '${(wsp[0] as num).toDouble().toStringAsFixed(6)},'
          '${(wsp[1] as num).toDouble().toStringAsFixed(6)}';
    }

    final sasiedzi = List.generate(
      komorki.length,
      (_) => <int>{},
    );

    final krawedzie = <String, List<int>>{};

    for (int i = 0; i < komorki.length; i++) {
      final vertices = komorki[i]['vertices'] as List;

      for (int j = 0; j < vertices.length; j++) {
        final a = kluczPunktu(vertices[j]);
        final b = kluczPunktu(
          vertices[(j + 1) % vertices.length],
        );

        final para = [a, b]..sort();
        final klucz = '${para[0]}|${para[1]}';

        krawedzie.putIfAbsent(klucz, () => []).add(i);
      }
    }

    for (final wpis in krawedzie.values) {
      if (wpis.length < 2) continue;

      for (final a in wpis) {
        for (final b in wpis) {
          if (a != b) {
            sasiedzi[a].add(b);
          }
        }
      }
    }

    final odwiedzone = <int>{};
    final skupiska = <List<Map<String, dynamic>>>[];

    for (int i = 0; i < komorki.length; i++) {
      if (odwiedzone.contains(i)) continue;

      final kolejka = <int>[i];
      final skupisko = <Map<String, dynamic>>[];

      odwiedzone.add(i);

      while (kolejka.isNotEmpty) {
        final aktualny = kolejka.removeAt(0);

        skupisko.add(komorki[aktualny]);

        for (final sasiad in sasiedzi[aktualny]) {
          if (odwiedzone.add(sasiad)) {
            kolejka.add(sasiad);
          }
        }
      }

      skupiska.add(skupisko);
    }

    skupiska.sort(
      (a, b) => b.length.compareTo(a.length),
    );

    return skupiska;
  }

  Future<void> pokazSkupiskaZnajomego({
    required int userId,
    required String nazwa,
    required Color kolor,
  }) async {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return Dialog(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: pobierzGeometrieZnajomego(userId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Pobieranie terytorium...'),
                    ],
                  ),
                );
              }

              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Nie udało się pobrać geometrii terytorium.',
                  ),
                );
              }

              final komorki = snapshot.data ?? [];

              if (komorki.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.map_outlined,
                        size: 48,
                        color: kolor,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        nazwa,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Brak zdobytych pól na tym terytorium.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('ZAMKNIJ'),
                      ),
                    ],
                  ),
                );
              }

              final skupiska = podzielNaSkupiska(komorki);

              return Container(
                constraints: BoxConstraints(
                  maxWidth: 460,
                  maxHeight: MediaQuery.of(dialogContext).size.height * 0.85,
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: kolor.withOpacity(0.18),
                          child: Icon(
                            Icons.person,
                            color: kolor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nazwa,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${komorki.length} zdobytych pól · '
                                '${skupiska.length} skupisk',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: skupiska.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final skupisko = skupiska[index];

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              final punkty = <LatLng>[];

                              for (final komorka in skupisko) {
                                final vertices =
                                    komorka['vertices'] as List;

                                for (final punkt in vertices) {
                                  final wsp = punkt as List;

                                  punkty.add(
                                    LatLng(
                                      (wsp[0] as num).toDouble(),
                                      (wsp[1] as num).toDouble(),
                                    ),
                                  );
                                }
                              }

                              if (punkty.isEmpty) return;

                              final granice = LatLngBounds.fromPoints(
                                punkty,
                              );

                              Navigator.pop(dialogContext);

                              if (!mapaGotowa) return;

                              sledzLokalizacje = false;

                              kontrolerMapy.fitCamera(
                                CameraFit.bounds(
                                  bounds: granice,
                                  padding: const EdgeInsets.all(55),
                                  maxZoom: 17,
                                ),
                              );

                              zaplanujPobranieSiatkiH3();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: kolor.withOpacity(0.25),
                                ),
                                color: kolor.withOpacity(0.05),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 110,
                                    height: 90,
                                    child: CustomPaint(
                                      painter: MiniaturaSkupiskaPainter(
                                        komorki: skupisko,
                                        kolor: kolor,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(width: 14),

                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Skupisko ${index + 1}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          '${skupisko.length} '
                                          '${skupisko.length == 1 ? "pole" : "pól"}',
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.zoom_in_map,
                                              size: 16,
                                              color: kolor,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Pokaż na mapie',
                                              style: TextStyle(
                                                color: kolor,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  Icon(
                                    Icons.chevron_right,
                                    color: kolor,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  void pokazMojeSkupiska() {
    if (aktualnyUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nie udało się ustalić ID zalogowanego gracza.'),
        ),
      );
      return;
    }

    pokazSkupiskaZnajomego(
      userId: aktualnyUserId!,
      nazwa: 'Moje terytorium',
      kolor: Colors.green,
    );
  }

  // =====================================================
  // ODTWARZANIE DANYCH PO PONOWNYM URUCHOMIENIU
  // =====================================================

  Future<void> _odtworzLokalnaAktywnosc() async {
    try {
      final dane = await LokalnyZapisAktywnosci.odczytaj();

      if (!mounted) return;

      if (dane != null) {
        final istniejeKlucz =
            (dane['clientRequestId'] as String?)?.trim().isNotEmpty == true;
        if (!istniejeKlucz) {
          dane['clientRequestId'] = const Uuid().v4();
          await _zapiszLokalnie(dane);
        }

        setState(() {
          oczekujacaAktywnosc = dane;
          clientRequestIdAktywnosci = dane['clientRequestId'] as String?;

          dystans = (dane['distanceKm'] as num?)?.toDouble() ?? 0;
          czasTrwania = (dane['durationSeconds'] as num?)?.toInt() ?? 0;

          final punkty = (dane['points'] as List<dynamic>? ?? []);

          punktyGPS
            ..clear()
            ..addAll(
              punkty.map(
                (p) => Map<String, dynamic>.from(p as Map),
              ),
            );

          trasa
            ..clear()
            ..addAll(
              punktyGPS.map(
                (p) => LatLng(
                  (p['latitude'] as num).toDouble(),
                  (p['longitude'] as num).toDouble(),
                ),
              ),
            );

          aktywnoscTrwa = false;
        });

        NotificationService.ostrzezenie(
          'Odnaleziono aktywność oczekującą na zapis. '
          'Możesz ponowić zapis.',
        );
      }
    } catch (blad) {
      debugPrint('Błąd odtwarzania aktywności: $blad');
    } finally {
      if (mounted) {
        setState(() {
          odtwarzanieLokalnegoZapisu = false;
        });
      }
    }
  }

  // =====================================================
  // ZAPISYWANIE KOPII LOKALNEJ
  // =====================================================

  Map<String, dynamic> _utworzDaneLokalne({
    required DateTime start,
    required DateTime koniec,
    required double dystansKm,
    required int czasSekundy,
    required List<Map<String, dynamic>> punkty,
    int? activityId,
    bool gpsSaved = false,
    bool h3Saved = false,
    int? newlyClaimedCells,
    bool creationUncertain = false,
    String? clientRequestId,
  }) {
    return {
      'startTime': start.toUtc().toIso8601String(),
      'endTime': koniec.toUtc().toIso8601String(),
      'distanceKm': dystansKm,
      'durationSeconds': czasSekundy,
      'points': punkty,
      'activityId': activityId,
      'gpsSaved': gpsSaved,
      'h3Saved': h3Saved,
      'newlyClaimedCells': newlyClaimedCells,
      'creationUncertain': creationUncertain,
      'clientRequestId':
          clientRequestId ?? clientRequestIdAktywnosci,
    };
  }

  Future<void> _zapiszLokalnie(Map<String, dynamic> dane) {
    final operacja = kolejkaZapisu.then((_) async {
      await LokalnyZapisAktywnosci.zapisz(dane);
    });

    // Kolejne zapisy mogą działać nawet po wcześniejszym błędzie,
    // ale błąd aktualnej operacji nadal trafia do jej wywołującego.
    kolejkaZapisu = operacja.then<void>(
      (_) {},
      onError: (Object blad, StackTrace stos) {
        debugPrint('Błąd lokalnego zapisu aktywności: $blad');
      },
    );

    return operacja;
  }

  // =====================================================
  // WYLOGOWANIE
  // =====================================================

  Future<void> obsluzWylogowanie() async {
    if (zapisAktywnosciTrwa) {
      NotificationService.ostrzezenie(
        'Trwa zapisywanie aktywności. Poczekaj na zakończenie.',
      );
      return;
    }

    if (aktywnoscTrwa) {
      final bool? potwierdzenie = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Wylogować się?'),
          content: const Text(
            'Aktywność jest w toku. Wylogowanie zakończy '
            'śledzenie bez zapisywania tej aktywności. '
            'Czy chcesz kontynuować?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Anuluj'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Wyloguj'),
            ),
          ],
        ),
      );

      if (potwierdzenie != true) return;

      await subskrypcjaGPS?.cancel();
      subskrypcjaGPS = null;

      timerKontroliGPS?.cancel();
      timerKontroliGPS = null;
      zegar?.cancel();
      zegar = null;

      // Zachowujemy dane lokalnie zamiast je bezpowrotnie kasować.
      final start = czasStartu;

      if (start != null) {
        final dane = _utworzDaneLokalne(
          start: start,
          koniec: DateTime.now().toUtc(),
          dystansKm: dystans,
          czasSekundy: czasTrwania,
          punkty: punktyGPS
              .map((p) => Map<String, dynamic>.from(p))
              .toList(),
        );

        await _zapiszLokalnie(dane);
      }

      if (!mounted) return;

      setState(() {
        aktywnoscTrwa = false;
      });
    }

    await subskrypcjaGPS?.cancel();
    subskrypcjaGPS = null;

    timerKontroliGPS?.cancel();
    timerKontroliGPS = null;
    zegar?.cancel();
    zegar = null;

    if (!mounted) return;

    await widget.onLogout();
  }

  // =====================================================
  // KOLORY GRACZY
  // =====================================================

  
  Color kolorGracza(int userId) {
    // ID użytkownika zamieniamy na stabilną wartość z zakresu 0–1.
    final int hash = (userId * 2654435761) & 0x7fffffff;

    final double pozycja = hash / 0x7fffffff;

    // Pomijamy czerwień i zieleń.
    // Wykorzystujemy odcienie niebieskie, turkusowe,
    // fioletowe, różowe i żółte.
    const List<double> zakresy = [
      35, 65,
      185, 315,
    ];

    const double dlugoscZakresu = 160;

    final double odcien = 185 + pozycja * dlugoscZakresu;

    return HSLColor.fromAHSL(
      1.0,
      odcien,
      0.80,
      0.48,
    ).toColor();
  }


  Color kolorObcegoGracza(int userId) {
    // Różne odcienie czerwieni:
    // od jasnej czerwieni do ciemnego bordo.
    final int indeks = (userId * 137) % 12;

    const List<double> jasnosci = [
      0.72,
      0.66,
      0.60,
      0.54,
      0.48,
      0.42,
      0.68,
      0.58,
      0.50,
      0.44,
      0.63,
      0.39,
    ];

    return HSLColor.fromAHSL(
      1.0,
      0.0, // Odcień czerwony
      0.78,
      jasnosci[indeks],
    ).toColor();
  }



  Color kolorPola(int? userId) {
    if (userId == null) {
      return Colors.blueGrey;
    }

    if (aktualnyUserId != null && userId == aktualnyUserId) {
      return Colors.green;
    }

    if (znajomiUserIds.contains(userId)) {
      return kolorGracza(userId);
    }

    return kolorObcegoGracza(userId);
  }

  
  void pokazLegende() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 420,
              maxHeight: MediaQuery.of(dialogContext).size.height * 0.85,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Nagłówek
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.palette_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Legenda mapy',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Sprawdź, kto kontroluje teren',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Zawartość
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TWOJE TERYTORIUM',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),

                        pozycjaLegendy(
                          kolor: Colors.green,
                          nazwa: 'Ty',
                          opis: 'Kliknij, aby zobaczyć swoje skupiska pól',
                          ikona: Icons.person_rounded,
                          onTap: () {
                            Navigator.pop(dialogContext);

                            if (aktualnyUserId == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Nie udało się ustalić ID zalogowanego gracza.'),
                                ),
                              );
                              return;
                            }

                            pokazSkupiskaZnajomego(
                              userId: aktualnyUserId!,
                              nazwa: 'Moje terytorium',
                              kolor: Colors.green,
                            );
                          },
                        ),

                        const SizedBox(height: 20),

                        const Text(
                          'ZNAJOMI',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),

                        if (znajomi.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              'Nie masz jeszcze znajomych.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        else
                          ...znajomi.map((znajomy) {
                            final int id =
                                (znajomy['id'] as num).toInt();
                            final String nazwa =
                                znajomy['username']?.toString() ??
                                    'Znajomy';

                            return pozycjaLegendy(
                              kolor: kolorGracza(id),
                              nazwa: nazwa,
                              opis: 'Kliknij, aby zobaczyć skupiska pól',
                              ikona: Icons.person_outline_rounded,
                              onTap: () {
                                Navigator.pop(dialogContext);

                                pokazSkupiskaZnajomego(
                                  userId: id,
                                  nazwa: nazwa,
                                  kolor: kolorGracza(id),
                                );
                              },
                            );
                          }),

                        const SizedBox(height: 20),

                        const Text(
                          'POZOSTAŁE POLA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),

                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.red.withOpacity(0.18),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: Colors.red.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.groups_rounded,
                                      color: Colors.red,
                                      size: 23,
                                    ),
                                  ),
                                  const SizedBox(width: 13),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Pozostali gracze',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(height: 3),
                                        Text(
                                          'Każdy gracz ma własny odcień czerwieni',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              Wrap(
                                spacing: 7,
                                runSpacing: 7,
                                children: List.generate(12, (index) {
                                  // Dobieramy ID tak, aby pokazać każdy
                                  // z 12 odcieni używanych przez aplikację.
                                  final int testoweId = ((index * 5) % 12) + 12;
                                  final Color kolor = kolorObcegoGracza(testoweId);

                                  return Container(
                                    width: 29,
                                    height: 29,
                                    decoration: BoxDecoration(
                                      color: kolor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Colors.black.withOpacity(0.12),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                        pozycjaLegendy(
                          kolor: Colors.blueGrey,
                          nazwa: 'Wolne pola',
                          opis: 'Teren bez właściciela',
                          ikona: Icons.grid_view_rounded,
                        ),

                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),

                // Przycisk zamknięcia
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'ZAMKNIJ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget pozycjaLegendy({
    required Color kolor,
    required String nazwa,
    required String opis,
    required IconData ikona,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        decoration: BoxDecoration(
          color: kolor.withOpacity(0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: kolor.withOpacity(0.20),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: kolor.withOpacity(0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                ikona,
                color: kolor,
                size: 23,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nazwa,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
              ),
            ),
            Container(
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: kolor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: kolor.withOpacity(0.5),
                  width: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // WIELOKĄTY H3
  // =====================================================

  List<Polygon> utworzWielokatyH3() {
    return siatkaH3.map((komorka) {
      final wierzcholki = (komorka['vertices'] as List).map((punkt) {
        final wspolrzedne = punkt as List;

        return LatLng(
          (wspolrzedne[0] as num).toDouble(),
          (wspolrzedne[1] as num).toDouble(),
        );
      }).toList();

      final int? userId = (komorka['userId'] as num?)?.toInt();

      final Color kolor = kolorPola(userId);

      return Polygon(
        points: wierzcholki,
        color: kolor.withOpacity(userId == null ? 0.08 : 0.45),
        borderColor: kolor,
        borderStrokeWidth: userId == null ? 1.0 : 2.0,
      );
    }).toList();
  }


  List<Polyline> utworzObwodkiTerytoriow() {
    final Map<String, Map<String, dynamic>> krawedzie = {};

    String kluczPunktu(LatLng punkt) {
      return '${punkt.latitude.toStringAsFixed(6)},'
          '${punkt.longitude.toStringAsFixed(6)}';
    }

    for (final komorka in siatkaH3) {
      final int? userId = (komorka['userId'] as num?)?.toInt();

      // Pomijamy wolne pola.
      if (userId == null) continue;

      final wierzcholki = (komorka['vertices'] as List).map((punkt) {
        final wspolrzedne = punkt as List;

        return LatLng(
          (wspolrzedne[0] as num).toDouble(),
          (wspolrzedne[1] as num).toDouble(),
        );
      }).toList();

      for (int i = 0; i < wierzcholki.length; i++) {
        final LatLng a = wierzcholki[i];
        final LatLng b = wierzcholki[(i + 1) % wierzcholki.length];

        final String kluczA = kluczPunktu(a);
        final String kluczB = kluczPunktu(b);

        final punkty = [kluczA, kluczB]..sort();

        final String kluczKrawedzi =
            '$userId|${punkty[0]}|${punkty[1]}';

        if (krawedzie.containsKey(kluczKrawedzi)) {
          krawedzie[kluczKrawedzi]!['liczba'] =
              (krawedzie[kluczKrawedzi]!['liczba'] as int) + 1;
        } else {
          krawedzie[kluczKrawedzi] = {
            'liczba': 1,
            'userId': userId,
            'punkty': [a, b],
          };
        }
      }
    }

    final List<Polyline> obwodki = [];

    for (final krawedz in krawedzie.values) {
      // Krawędź występująca tylko raz jest zewnętrzną krawędzią
      // terytorium danego gracza.
      if (krawedz['liczba'] != 1) continue;

      final int userId = krawedz['userId'] as int;
      final List<LatLng> punkty =
          (krawedz['punkty'] as List).cast<LatLng>();

      obwodki.add(
        Polyline(
          points: punkty,
          color: kolorPola(userId),
          strokeWidth: 4,
        ),
      );
    }

    return obwodki;
  }


  // =====================================================
  // POBIERANIE SIATKI H3
  // =====================================================

  Future<void> pobierzSiatkeH3({
    required double minLat,
    required double minLng,
    required double maxLat,
    required double maxLng,
  }) async {
    final uri = Uri.parse(
      '$api/activities/territory/grid',
    ).replace(
      queryParameters: {
        'minLat': minLat.toString(),
        'minLng': minLng.toString(),
        'maxLat': maxLat.toString(),
        'maxLng': maxLng.toString(),
      },
    );

    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 20)),
      );

      if (!mounted) return;

      if (odpowiedz.statusCode == 200) {
        final dane = jsonDecode(odpowiedz.body) as Map<String, dynamic>;
        final pola = (dane['cells'] as List<dynamic>)
            .cast<Map<String, dynamic>>();

        setState(() => siatkaH3 = pola);
      } else {
        debugPrint('Błąd pobierania siatki: HTTP ${odpowiedz.statusCode}');
      }
    } catch (blad) {
      debugPrint('Błąd pobierania siatki H3: $blad');
    }
  }

  void zaplanujPobranieSiatkiH3() {
    ponowPobranieSiatkiH3 = true;
    timerSiatkiH3?.cancel();

    timerSiatkiH3 = Timer(
      const Duration(milliseconds: 200),
      () async {
        if (!mounted || pobieranieSiatkiH3) return;

        ponowPobranieSiatkiH3 = false;

        final granice = kontrolerMapy.camera.visibleBounds;

        final szerokosc = granice.east - granice.west;
        final wysokosc = granice.north - granice.south;

        if (szerokosc <= 0 ||
            wysokosc <= 0 ||
            szerokosc * wysokosc > 0.05) {
          return;
        }

        pobieranieSiatkiH3 = true;

        try {
          await pobierzSiatkeH3(
            minLat: granice.south,
            minLng: granice.west,
            maxLat: granice.north,
            maxLng: granice.east,
          );
        } finally {
          pobieranieSiatkiH3 = false;

          if (ponowPobranieSiatkiH3 && mounted) {
            zaplanujPobranieSiatkiH3();
          }
        }
      },
    );
  }

  // =====================================================
  // ODŚWIEŻANIE MAPY
  // =====================================================

  Future<void> odswiezMapePoAktywnosci() async {
    if (!mounted) return;

    await pobierzZdobytePolaH3();

    if (!mounted) return;

    zaplanujPobranieSiatkiH3();
  }

  // =====================================================
  // POBIERANIE ZDOBYTYCH PÓL H3
  // =====================================================

  Future<void> pobierzZdobytePolaH3() async {
    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse('$api/activities/territory/cells'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 15)),
      );

      if (!mounted) return;

      if (odpowiedz.statusCode == 200) {
        final dane = jsonDecode(odpowiedz.body) as Map<String, dynamic>;

        final komorki =
            (dane['cells'] as List<dynamic>).cast<String>();

        setState(() => zdobyteKomorkiH3 = komorki);
      } else {
        debugPrint('Błąd pobierania pól H3: HTTP ${odpowiedz.statusCode}');
      }
    } catch (blad) {
      debugPrint('Błąd pobierania H3: $blad');
    }
  }

  Future<void> pobierzZnajomych() async {
    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse('$api/friends'),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (!mounted) return;

      if (odpowiedz.statusCode == 200) {
        final dane = jsonDecode(odpowiedz.body) as List<dynamic>;

        final listaZnajomych = dane
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

        setState(() {
          znajomi = listaZnajomych;

          znajomiUserIds = listaZnajomych
              .map((e) => (e['id'] as num).toInt())
              .toSet();

          nazwyZnajomych = {
            for (final znajomy in listaZnajomych)
              (znajomy['id'] as num).toInt():
                  znajomy['username']?.toString() ?? 'Znajomy',
          };
        });
      } else {
        debugPrint(
          'Błąd pobierania znajomych: HTTP ${odpowiedz.statusCode}',
        );
      }
    } catch (blad) {
      debugPrint('Błąd pobierania znajomych: $blad');
    }
  }

  // =====================================================
  // LOKALIZACJA
  // =====================================================
  Future<void> pobierzLokalizacje() async {
    if (sprawdzanieGPS) return;

    setState(() {
      sprawdzanieGPS = true;
    });

    try {
      // Sprawdzenie, czy usługa lokalizacji jest włączona.
      final bool wlaczonaLokalizacja =
          await Geolocator.isLocationServiceEnabled();

      if (!mounted) return;

      if (!wlaczonaLokalizacja) {
        NotificationService.blad(
          'GPS jest wyłączony. Włącz lokalizację w ustawieniach telefonu.',
        );
        return;
      }

      // Sprawdzenie uprawnień.
      LocationPermission uprawnienie =
          await Geolocator.checkPermission();

      if (uprawnienie == LocationPermission.denied) {
        uprawnienie = await Geolocator.requestPermission();
      }

      if (!mounted) return;

      if (uprawnienie == LocationPermission.denied ||
          uprawnienie == LocationPermission.deniedForever) {
        NotificationService.blad(
          'Brak uprawnień do lokalizacji GPS.',
        );
        return;
      }

      // Pobranie aktualnej lokalizacji z limitem czasu.
      final pozycja = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      if (!mounted) return;

      if (!pozycja.accuracy.isFinite ||
          pozycja.accuracy > 50) {
        NotificationService.blad(
          'Sygnał GPS jest zbyt niedokładny. Spróbuj ponownie.',
        );
        return;
      }

      final wiekPomiaru = DateTime.now()
          .toUtc()
          .difference(pozycja.timestamp.toUtc())
          .inSeconds;

      if (wiekPomiaru < 0 || wiekPomiaru > 30) {
        NotificationService.blad(
          'Lokalizacja GPS jest nieaktualna. Spróbuj ponownie.',
        );
        return;
      }

      final nowaPozycja = LatLng(
        pozycja.latitude,
        pozycja.longitude,
      );

      setState(() {
        mojaPozycja = nowaPozycja;
      });

      if (mapaGotowa) {
        sledzLokalizacje = true;
        kontrolerMapy.move(nowaPozycja, 16.0);
      }

      zaplanujPobranieSiatkiH3();

      NotificationService.sukces(
        'Lokalizacja została odświeżona.',
      );

    } on TimeoutException catch (blad) {
      debugPrint('Przekroczono czas oczekiwania na GPS: $blad');

      if (!mounted) return;

      NotificationService.blad(
        'Nie znaleziono sygnału GPS w ciągu 15 sekund. '
        'Sprawdź lokalizację w telefonie i spróbuj ponownie.',
      );
    } catch (blad) {
      debugPrint('Błąd pobierania lokalizacji: $blad');

      if (!mounted) return;

      NotificationService.blad(
        'Nie udało się pobrać lokalizacji GPS.',
      );

    } finally {
      if (mounted) {
        setState(() {
          sprawdzanieGPS = false;
        });
      }
    }
  }


  // =====================================================
  // ROZPOCZĘCIE AKTYWNOŚCI
  // =====================================================
  Future<void> rozpocznijAktywnosc() async {
    if (aktywnoscTrwa ||
        zapisAktywnosciTrwa ||
        jestNiezapisanaAktywnosc ||
        odtwarzanieLokalnegoZapisu ||
        sprawdzanieGPS) {
      return;
    }

    setState(() {
      sprawdzanieGPS = true;
    });

    try {
      // Sprawdzamy, czy lokalizacja w telefonie jest włączona.
      final gpsWlaczony =
          await Geolocator.isLocationServiceEnabled();

      if (!gpsWlaczony) {
        NotificationService.ostrzezenie(
          'Brak lokalizacji. Włącz GPS w telefonie.',
        );
        return;
      }

      // Sprawdzamy uprawnienia aplikacji.
      LocationPermission uprawnienie =
          await Geolocator.checkPermission();

      if (uprawnienie == LocationPermission.denied) {
        uprawnienie = await Geolocator.requestPermission();
      }

      if (uprawnienie == LocationPermission.denied ||
          uprawnienie == LocationPermission.deniedForever) {
        NotificationService.ostrzezenie(
          'Brak lokalizacji. Aplikacja nie ma uprawnień do GPS.',
        );
        return;
      }

      if (!mounted) return;

        
      // Pobieramy aktualną lokalizację GPS.
      // Jeśli telefon nie ma jeszcze pomiaru, czekamy na nowy.
      final pozycja = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 30),
        ),
      );

      if (!mounted) return;

      // Sprawdzamy dokładność pomiaru.
      if (!pozycja.accuracy.isFinite ||
          pozycja.accuracy > 50) {
        NotificationService.blad(
          'Sygnał GPS jest zbyt niedokładny. Spróbuj ponownie.',
        );
        return;
      }

      // Sprawdzamy aktualność pomiaru.
      final wiekPomiaru = DateTime.now()
          .toUtc()
          .difference(pozycja.timestamp.toUtc())
          .inSeconds;

      if (wiekPomiaru < 0 || wiekPomiaru > 30) {
        NotificationService.blad(
          'Nie udało się uzyskać aktualnej lokalizacji GPS. Spróbuj ponownie.',
        );
        return;
      }

      final nowaPozycja = LatLng(
        pozycja.latitude,
        pozycja.longitude,
      );

      setState(() {
        mojaPozycja = nowaPozycja;
      });

      // Ustawiamy mapę na aktualnej pozycji.
      if (mapaGotowa) {
        sledzLokalizacje = true;
        kontrolerMapy.move(nowaPozycja, 16.0);
      }
    } on TimeoutException {
      if (mounted) {
        NotificationService.blad(
          'Brak lokalizacji GPS. Włącz lokalizację w telefonie i spróbuj ponownie.',
        );
      }
      return;
    } catch (blad) {
      debugPrint('Błąd sprawdzania GPS przed startem: $blad');

      if (mounted) {
        NotificationService.blad(
          'Brak lokalizacji GPS. Włącz lokalizację w telefonie i spróbuj ponownie.',
        );
      }
      return;
    } finally {
      if (mounted) {
        setState(() {
          sprawdzanieGPS = false;
        });
      }
    }

    if (!mounted) return;

    // Dopiero po poprawnym sprawdzeniu GPS rozpoczynamy aktywność.
    final teraz = DateTime.now().toUtc();

    final clientRequestId = const Uuid().v4();

    trasa.clear();
    punktyGPS.clear();

    odcinkiTrasy.clear();
    odcinkiTrasy.add([]);
    dystans = 0;
    czasTrwania = 0;
    czasStartu = teraz;
    clientRequestIdAktywnosci = clientRequestId;

    // if (mojaPozycja != null) {
    //   trasa.add(mojaPozycja!);
    //   odcinkiTrasy.last.add(mojaPozycja!);
    //   punktyGPS.add({
    //     'latitude': mojaPozycja!.latitude,
    //     'longitude': mojaPozycja!.longitude,
    //     'recordedAt': teraz.toIso8601String(),
    //     'accuracyMeters': null,
    //   });
    // }

    // Klucz idempotencji i początkowy stan trasy trafiają na dysk
    // zanim rozpoczniemy śledzenie GPS.
    final daneStartowe = _utworzDaneLokalne(
      start: teraz,
      koniec: teraz,
      dystansKm: 0,
      czasSekundy: 0,
      punkty: punktyGPS
          .map((p) => Map<String, dynamic>.from(p))
          .toList(),
      clientRequestId: clientRequestId,
    );

    try {
      await _zapiszLokalnie(daneStartowe);
    } catch (blad) {
      debugPrint('Nie udało się zabezpieczyć początku aktywności: $blad');
      clientRequestIdAktywnosci = null;
      czasStartu = null;
      trasa.clear();
      punktyGPS.clear();
      if (mounted) {
        NotificationService.blad(
          'Nie można rozpocząć aktywności: brak możliwości zapisu danych na urządzeniu.',
        );
      }
      return;
    }

    if (!mounted) return;

    setState(() {
      aktywnoscTrwa = true;
    });

    NotificationService.sukces('Rozpoczęto aktywność.');

    ostatniOdczytGPS = null;
    gpsUtracony = false;
    oczekiwanieNaPierwszyGPS = true;

    // Stream może milczeć, gdy urządzenie nie dostarcza pozycji.
    // Kontrolujemy to osobno, aby pokazać użytkownikowi stan GPS.
    timerKontroliGPS?.cancel();
    timerKontroliGPS = Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (!mounted || !aktywnoscTrwa) return;

        final ostatni = ostatniOdczytGPS;

        final brakSyg = ostatni != null &&
            DateTime.now().toUtc().difference(ostatni).inSeconds >= 20;

        if (brakSyg != gpsUtracony) {
          setState(() => gpsUtracony = brakSyg);
          if (brakSyg) {
            NotificationService.ostrzezenie(
              'Utracono sygnał GPS. Dystans i teren nie są naliczane. Możesz zakończyć aktywność.',
            );
          } else {
            NotificationService.sukces(
              'Sygnał GPS odzyskany. Śledzenie wznowione.',
            );
          }
        }
      },
    );

    zegar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted ||
          !aktywnoscTrwa ||
          gpsUtracony ||
          oczekiwanieNaPierwszyGPS) {
        return;
      }

      setState(() {
        czasTrwania++;
      });
    });

    subskrypcjaGPS = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
      ),
    ).listen(
      (Position pozycja) {
        // Nie wykorzystujemy bardzo niedokładnych pomiarów.
        if (pozycja.accuracy.isNaN || pozycja.accuracy > 50) return;

        ostatniOdczytGPS = DateTime.now().toUtc();

        if (oczekiwanieNaPierwszyGPS) {
          oczekiwanieNaPierwszyGPS = false;

          debugPrint('Otrzymano pierwszy poprawny pomiar GPS.');
        }

        if (gpsUtracony && mounted) {
          // Rozpoczynamy nowy, niezależny odcinek trasy.
          odcinkiTrasy.add([]);

          setState(() => gpsUtracony = false);

          NotificationService.sukces(
            'Sygnał GPS odzyskany. Rozpoczęto nowy odcinek trasy.',
          );
        }

        final nowyPunkt = LatLng(
          pozycja.latitude,
          pozycja.longitude,
        );

        if (!mounted || !aktywnoscTrwa) return;

        setState(() {
          final aktualnyOdcinek = odcinkiTrasy.last;

          // Dystans liczymy tylko wewnątrz bieżącego odcinka.
          if (aktualnyOdcinek.isNotEmpty) {
            final poprzedniPunkt = aktualnyOdcinek.last;

            final odleglosc = Geolocator.distanceBetween(
              poprzedniPunkt.latitude,
              poprzedniPunkt.longitude,
              nowyPunkt.latitude,
              nowyPunkt.longitude,
            );

            dystans += odleglosc / 1000;
          }

          aktualnyOdcinek.add(nowyPunkt);
          trasa.add(nowyPunkt);

          punktyGPS.add({
            'latitude': pozycja.latitude,
            'longitude': pozycja.longitude,
            'recordedAt': pozycja.timestamp.toUtc().toIso8601String(),
            'accuracyMeters': pozycja.accuracy,
          });

          mojaPozycja = nowyPunkt;
        });

        // Automatyczne podążanie mapy za użytkownikiem.
        if (mapaGotowa && sledzLokalizacje) {
          kontrolerMapy.move(
            nowyPunkt,
            kontrolerMapy.camera.zoom,
          );
        }

        // Zapisujemy kopię roboczą również w trakcie aktywności.
        final start = czasStartu;

        if (start != null) {
          final dane = _utworzDaneLokalne(
            start: start,
            koniec: DateTime.now().toUtc(),
            dystansKm: dystans,
            czasSekundy: czasTrwania,
            punkty: punktyGPS
                .map((p) => Map<String, dynamic>.from(p))
                .toList(),
          );

          unawaited(_zapiszLokalnie(dane));
        }
      },
      onError: (Object blad) {
        debugPrint('Błąd strumienia GPS: $blad');

        if (!mounted) return;

        setState(() {
          oczekiwanieNaPierwszyGPS = false;
          gpsUtracony = true;
        });
        NotificationService.ostrzezenie(
          'Utracono sygnał GPS. Dystans i teren nie są naliczane. Możesz zakończyć aktywność.',
        );
      },
    );
  }

  // =====================================================
  // ZAPIS AKTYWNOŚCI NA SERWERZE
  // =====================================================

  Future<bool> zapiszAktywnoscNaSerwerze() async {
    final dane = oczekujacaAktywnosc;

    if (dane == null) return false;
    
    // ZANIM wykonamy jakiekolwiek żądanie do serwera,
    // musimy potwierdzić trwały zapis aktualnego stanu.
    try {
      await _zapiszLokalnie(dane);
    } catch (blad) {
      debugPrint('Nie można rozpocząć wysyłania danych: $blad');

      if (mounted) {
        NotificationService.blad(
          'Nie udało się zabezpieczyć aktywności na urządzeniu. '
          'Nie wysłano danych na serwer.',
        );
      }

      return false;
    }

    // Etap 1: utworzenie aktywności. Ten sam UUID jest używany
    // przy każdym ponowieniu, także po timeout lub utracie odpowiedzi.
    int? activityId = (dane['activityId'] as num?)?.toInt();

    if (activityId == null) {
      String? clientRequestId =
          (dane['clientRequestId'] as String?)?.trim();

      if (clientRequestId == null || clientRequestId.isEmpty) {
        clientRequestId = const Uuid().v4();
        dane['clientRequestId'] = clientRequestId;
      }
      clientRequestIdAktywnosci = clientRequestId;

      // Zapis klucza musi zakończyć się przed wysłaniem POST.
      try {
        await _zapiszLokalnie(dane);
      } catch (blad) {
        debugPrint('Nie udało się zapisać klucza idempotencji: $blad');
        if (mounted) {
          NotificationService.blad(
            'Nie wysłano aktywności: nie udało się zapisać klucza na urządzeniu.',
          );
        }
        return false;
      }

      final Uri adres = Uri.parse('$api/activities');

      final Map<String, dynamic> payload = {
        'clientRequestId': clientRequestId,
        'startTime': dane['startTime'],
        'endTime': dane['endTime'],
        'distanceMeters':
            (dane['distanceKm'] as num).toDouble() * 1000,
        'durationSeconds': dane['durationSeconds'],
      };

      try {
        final odpowiedz = await AuthService.authorizedRequest(
          request: (token) => http.post(
            adres,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(payload),
          ).timeout(const Duration(seconds: 15)),
        );

        if (odpowiedz.statusCode == 201 ||
            odpowiedz.statusCode == 200) {
          final zapisaneDane =
              jsonDecode(odpowiedz.body) as Map<String, dynamic>;

          activityId = (zapisaneDane['id'] as num?)?.toInt();

          if (activityId == null) {
            // Aktywność mogła powstać, ale nie mamy jej ID.
            dane['creationUncertain'] = true;
            await _zapiszLokalnie(dane);

            if (mounted) {
              NotificationService.ostrzezenie(
                'Serwer utworzył aktywność, ale nie zwrócił ID. '
                'Zachowano dane lokalnie.',
              );
            }

            return false;
          }

          // Bardzo ważne: zapisujemy ID natychmiast.
          // Kolejna próba nie utworzy drugiej aktywności.
          dane['activityId'] = activityId;
          dane['creationUncertain'] = false;
          dane['clientRequestId'] = clientRequestId;

          await _zapiszLokalnie(dane);

          if (mounted) {
            setState(() {
              oczekujacaAktywnosc = dane;
              clientRequestIdAktywnosci =
                  dane['clientRequestId'] as String?;
            });
          }
        } else if (odpowiedz.statusCode == 401) {
          if (mounted) {
            NotificationService.blad(
              'Sesja wygasła. Zaloguj się ponownie.',
            );
          }
          return false;
        } else if (odpowiedz.statusCode == 403) {
          if (mounted) {
            NotificationService.blad(
              'Brak uprawnień do zapisania aktywności.',
            );
          }
          return false;
        } else {
          debugPrint(
            'Błąd tworzenia aktywności: HTTP '
            '${odpowiedz.statusCode}; ${odpowiedz.body}',
          );

          if (mounted) {
            NotificationService.blad(
              'Serwer odrzucił zapis aktywności '
              '(HTTP ${odpowiedz.statusCode}).',
            );
          }
          return false;
        }
      } on TimeoutException catch (blad) {
        debugPrint('Timeout tworzenia aktywności: $blad');

        // Zachowujemy ten sam clientRequestId. Po wdrożeniu
        // idempotencji w backendzie bezpieczne jest ponowienie POST.
        if (mounted) {
          NotificationService.ostrzezenie(
            'Brak odpowiedzi serwera. Aktywność zachowano lokalnie; '
            'możesz bezpiecznie ponowić zapis.',
          );
        }
        return false;
      } catch (blad) {
        debugPrint('Błąd tworzenia aktywności: $blad');

        // Nie zmieniamy UUID i nie blokujemy retry.
        if (mounted) {
          NotificationService.ostrzezenie(
            'Nie udało się potwierdzić utworzenia aktywności. '
            'Dane pozostały na urządzeniu; możesz ponowić zapis.',
          );
        }
        return false;
      }
    }

    // Etap 2: zapis punktów GPS.
    if (dane['gpsSaved'] != true) {
      final bool zapisanoGPS = await zapiszPunktyGPSNaSerwerze(
        activityId: activityId,
        punkty: (dane['points'] as List<dynamic>)
            .map((p) => Map<String, dynamic>.from(p as Map))
            .toList(),
      );

      if (!zapisanoGPS) {
        if (mounted) {
          NotificationService.ostrzezenie(
            'Aktywność istnieje na serwerze, ale zapis GPS się nie udał. '
            'Możesz ponowić zapis.',
          );
        }
        return false;
      }

      dane['gpsSaved'] = true;
      await _zapiszLokalnie(dane);

      if (mounted) {
        setState(() {
          oczekujacaAktywnosc = dane;
          clientRequestIdAktywnosci = dane['clientRequestId'] as String?;
        });
      }
    }

    // Etap 3: rozliczenie pól H3.
    if (dane['h3Saved'] != true) {
      final int? nowePola = await zdobadzPolaH3NaSerwerze(
        activityId: activityId,
      );

      if (nowePola == null) {
        if (mounted) {
          NotificationService.ostrzezenie(
            'Aktywność i GPS zapisane. Rozliczenie H3 nie powiodło się. '
            'Możesz ponowić ten etap.',
          );
        }
        return false;
      }

      dane['h3Saved'] = true;
      dane['newlyClaimedCells'] = nowePola;

      await _zapiszLokalnie(dane);

      if (mounted) {
        setState(() {
          oczekujacaAktywnosc = dane;
          clientRequestIdAktywnosci = dane['clientRequestId'] as String?;
        });
      }
    }

    // Wszystkie etapy zakończone.
    // Pobieramy szczegółowe podsumowanie z serwera.
    final int idAktywnosci = activityId!;

    final Map<String, dynamic>? podsumowanie =
        await pobierzPodsumowanieAktywnosci(idAktywnosci);

    // Usuwamy lokalny zapis dopiero po zakończeniu rozliczenia.
    await LokalnyZapisAktywnosci.usun();

    if (!mounted) return true;

    setState(() {
      oczekujacaAktywnosc = null;
      punktyGPS.clear();
      trasa.clear();
      dystans = 0;
      czasTrwania = 0;
      czasStartu = null;
      clientRequestIdAktywnosci = null;
    });

    await odswiezMapePoAktywnosci();

    if (!mounted) return true;

    if (podsumowanie != null) {
      await pokazPodsumowanieAktywnosci(podsumowanie);
    } else {
      NotificationService.ostrzezenie(
        'Aktywność została zapisana, ale nie udało się pobrać podsumowania.',
      );
    }

    return true;
  }


Future<Map<String, dynamic>?> pobierzPodsumowanieAktywnosci(
  int activityId,
) async {
  final Uri adres = Uri.parse(
    '$api/activities/$activityId/summary',
  );

  try {
    final odpowiedz = await AuthService.authorizedRequest(
      request: (token) => http.get(
        adres,
        headers: {
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 15)),
    );

    if (odpowiedz.statusCode == 200) {
      return jsonDecode(odpowiedz.body) as Map<String, dynamic>;
    }

    debugPrint(
      'Błąd pobierania podsumowania: '
      'HTTP ${odpowiedz.statusCode}; ${odpowiedz.body}',
    );
    return null;
  } catch (blad) {
    debugPrint('Błąd pobierania podsumowania aktywności: $blad');
    return null;
  }
}

void pokazZasadyPunktacji() {
  showDialog(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.stars_rounded, color: Colors.amber),
            SizedBox(width: 10),
            Text('Zasady punktacji'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.route, color: Colors.blue),
              title: Text('Przebyty dystans'),
              subtitle: Text('Za każdy przebyty kilometr'),
              trailing: Text(
                '+1 pkt',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.grid_view, color: Colors.blueGrey),
              title: Text('Neutralne pole H3'),
              subtitle: Text('Zdobycie wolnego pola'),
              trailing: Text(
                '+10 pkt',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.flag, color: Colors.red),
              title: Text('Pole przeciwnika'),
              subtitle: Text('Przejęcie pola innego gracza'),
              trailing: Text(
                '+20 pkt',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('ROZUMIEM'),
          ),
        ],
      );
    },
  );
}

Future<void> pokazPodsumowanieAktywnosci(
    Map<String, dynamic> dane,
  ) async {
    if (!mounted) return;

    final int punkty =
        (dane['points'] as num?)?.toInt() ?? 0;

    final double dystansMetry =
        (dane['distance_meters'] as num?)?.toDouble() ?? 0;

    final int czasSekundy =
        (dane['duration_seconds'] as num?)?.toInt() ?? 0;

    final int punktyDystans =
        (dane['distance_points'] as num?)?.toInt() ?? 0;

    final int punktyNeutralne =
        (dane['neutral_points'] as num?)?.toInt() ?? 0;

    final int liczbaNeutralnych =
        (dane['neutral_cells'] as num?)?.toInt() ?? 0;

    final int punktyPrzejecie =
        (dane['enemy_points'] as num?)?.toInt() ?? 0;

    final int liczbaPrzejec =
        (dane['enemy_cells'] as num?)?.toInt() ?? 0;

    final int nowePola =
        (dane['newly_claimed_cells'] as num?)?.toInt() ?? 0;

    final String dystansKm =
        (dystansMetry / 1000).toStringAsFixed(2);

    final int godziny = czasSekundy ~/ 3600;
    final int minuty = (czasSekundy % 3600) ~/ 60;
    final int sekundy = czasSekundy % 60;

    final String czas = godziny > 0
        ? '${godziny} godz. ${minuty} min'
        : '${minuty} min ${sekundy} sek.';

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Column(
            children: [
              Icon(
                Icons.emoji_events,
                size: 52,
                color: Colors.amber,
              ),
              SizedBox(height: 8),
              Text(
                'Aktywność zakończona!',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'ŁĄCZNIE ZDOBYTE PUNKTY',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$punkty',
                        style: const TextStyle(
                          fontSize: 38,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      const Text('punktów'),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'PUNKTY ZA KRYTERIA',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 10),

                _wierszPodsumowania(
                  'Dystans ($dystansKm km)',
                  '+$punktyDystans pkt',
                ),
                _wierszPodsumowania(
                  'Pola neutralne ($liczbaNeutralnych)',
                  '+$punktyNeutralne pkt',
                ),
                _wierszPodsumowania(
                  'Pola przejęte ($liczbaPrzejec)',
                  '+$punktyPrzejecie pkt',
                ),

                const Divider(height: 24),

                const Text(
                  'STATYSTYKI AKTYWNOŚCI',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 10),

                _wierszPodsumowania('Dystans', '$dystansKm km'),
                _wierszPodsumowania('Czas', czas),
                _wierszPodsumowania('Zdobyte nowe pola', '$nowePola'),
              ],
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                },
                child: const Text('ZAMKNIJ'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _wierszPodsumowania(String nazwa, String wartosc) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              nazwa,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            wartosc,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }


  // =====================================================
  // ZAPIS PUNKTÓW GPS NA SERWERZE
  // =====================================================

  Future<bool> zapiszPunktyGPSNaSerwerze({
    required int activityId,
    required List<Map<String, dynamic>> punkty,
  }) async {
    if (punkty.isEmpty) {
      // Pusta trasa może być prawidłowa, jeśli użytkownik
      // nie uzyskał żadnego punktu GPS.
      return true;
    }

    final Uri adres = Uri.parse(
      '$api/activities/$activityId/points',
    );

    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.post(
          adres,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(punkty),
        ).timeout(const Duration(seconds: 20)),
      );

      if (odpowiedz.statusCode == 201 ||
          odpowiedz.statusCode == 200) {
        debugPrint(
          'Zapisano ${punkty.length} punktów GPS dla aktywności $activityId.',
        );
        return true;
      }

      debugPrint(
        'Błąd zapisu GPS: HTTP ${odpowiedz.statusCode}; '
        '${odpowiedz.body}',
      );

      return false;
    } catch (blad) {
      debugPrint('Błąd zapisu GPS: $blad');
      return false;
    }
  }

  // =====================================================
  // ZDOBYWANIE PÓL H3 NA SERWERZE
  // =====================================================

  Future<int?> zdobadzPolaH3NaSerwerze({
    required int activityId,
  }) async {
    final Uri adres = Uri.parse(
      '$api/activities/$activityId/territory/claim',
    );

    try {
      final odpowiedz = await AuthService.authorizedRequest(
        request: (token) => http.post(
          adres,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 20)),
      );

      debugPrint(
        'Zdobywanie pól H3: HTTP ${odpowiedz.statusCode}',
      );

      if (odpowiedz.statusCode == 200 ||
          odpowiedz.statusCode == 201) {
        final dane =
            jsonDecode(odpowiedz.body) as Map<String, dynamic>;

        final liczba =
            (dane['newlyClaimedCells'] as num?)?.toInt();

        if (liczba == null) {
          debugPrint('Brak newlyClaimedCells w odpowiedzi.');
          return null;
        }

        await pobierzZdobytePolaH3();

        return liczba;
      }

      debugPrint(
        'Błąd rozliczania H3: HTTP ${odpowiedz.statusCode}; '
        '${odpowiedz.body}',
      );

      return null;
    } catch (blad) {
      debugPrint('Błąd zdobywania pól H3: $blad');
      return null;
    }
  }

  // =====================================================
  // PONAWIANIE ZAPISU
  // =====================================================

  Future<void> ponowZapisAktywnosci() async {
    if (zapisAktywnosciTrwa || oczekujacaAktywnosc == null) {
      return;
    }

    setState(() => zapisAktywnosciTrwa = true);

    NotificationService.informacja(
      'Ponawianie zapisu aktywności...',
    );

    try {
      await zapiszAktywnoscNaSerwerze();
    } catch (blad) {
      debugPrint('Błąd ponawiania zapisu: $blad');

      if (mounted) {
        NotificationService.blad(
          'Nie udało się dokończyć zapisu. Dane nadal są na urządzeniu.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => zapisAktywnosciTrwa = false);
      }
    }
  }


  // =====================================================
  // USUWANIE OCZEKUJĄCEJ AKTYWNOŚCI
  // =====================================================

  Future<void> usunOczekujacaAktywnosc() async {
    if (aktywnoscTrwa ||
        zapisAktywnosciTrwa ||
        odtwarzanieLokalnegoZapisu ||
        oczekujacaAktywnosc == null) {
      return;
    }

    final int? activityId =
        (oczekujacaAktywnosc!['activityId'] as num?)?.toInt();
    final bool creationUncertain =
        oczekujacaAktywnosc!['creationUncertain'] == true;

    final String ostrzezenieUsuwania;
    if (activityId != null) {
      ostrzezenieUsuwania =
          'Trasa i dane oczekującego zapisu zostaną usunięte z tego urządzenia. '
          'Uwaga: aktywność została już utworzona na serwerze '
          '(ID: $activityId), więc jej rekord serwerowy NIE zostanie usunięty.';
    } else if (creationUncertain) {
      ostrzezenieUsuwania =
          'Trasa i dane zostaną trwale usunięte z tego urządzenia. '
          'Ponieważ odpowiedź serwera po utworzeniu aktywności była niepewna, '
          'rekord mógł już powstać na serwerze. Usunięcie lokalnych danych '
          'nie usunie ewentualnego rekordu serwerowego.';
    } else {
      ostrzezenieUsuwania =
          'Trasa i dane aktywności zostaną trwale usunięte z tego urządzenia. '
          'Nie będzie można ich odzyskać.';
    }

    final bool? potwierdzenie = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usunąć oczekującą aktywność?'),
        content: Text(ostrzezenieUsuwania),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );

    if (potwierdzenie != true || !mounted) return;

    // Czekamy na zakończenie wcześniejszych zapisów pliku,
    // aby nie nadpisały ponownie usuniętej aktywności.
    try {
      await kolejkaZapisu;
      await LokalnyZapisAktywnosci.usun();
    } catch (blad) {
      debugPrint('Nie udało się usunąć lokalnej aktywności: $blad');

      if (mounted) {
        NotificationService.blad(
          'Nie udało się usunąć aktywności z urządzenia.',
        );
      }
      return;
    }

    if (!mounted) return;

    setState(() {
      oczekujacaAktywnosc = null;
      clientRequestIdAktywnosci = null;
      czasStartu = null;
      dystans = 0;
      czasTrwania = 0;
      punktyGPS.clear();
      trasa.clear();
    });

    NotificationService.sukces(
      activityId == null
          ? 'Usunięto oczekującą aktywność z urządzenia.'
          : 'Usunięto lokalne dane. Rekord aktywności na serwerze pozostał.',
    );
  }

  // =====================================================
  // ZATRZYMYWANIE AKTYWNOŚCI
  // =====================================================

  Future<void> zatrzymajAktywnosc() async {
    if (!aktywnoscTrwa || zapisAktywnosciTrwa) return;

    final start = czasStartu;
    final koniec = DateTime.now().toUtc();
    final koncowyDystans = dystans;
    final koncowyCzas = czasTrwania;

    await subskrypcjaGPS?.cancel();
    subskrypcjaGPS = null;

    timerKontroliGPS?.cancel();
    timerKontroliGPS = null;
    zegar?.cancel();
    zegar = null;

    if (!mounted) return;

    setState(() {
      gpsUtracony = false;
      aktywnoscTrwa = false;
      zapisAktywnosciTrwa = true;
    });

    try {
      if (start == null) {
        NotificationService.blad(
          'Nie można zapisać aktywności bez czasu startu.',
        );
        return;
      }

      // Najpierw trwały zapis na urządzeniu.
      // Dopiero potem komunikacja z serwerem.
      final dane = _utworzDaneLokalne(
        start: start,
        koniec: koniec,
        dystansKm: koncowyDystans,
        czasSekundy: koncowyCzas,
        punkty: punktyGPS
            .map((p) => Map<String, dynamic>.from(p))
            .toList(),
      );

      await _zapiszLokalnie(dane);

      if (!mounted) return;

      setState(() {
        oczekujacaAktywnosc = dane;
        clientRequestIdAktywnosci = dane['clientRequestId'] as String?;
      });

      NotificationService.informacja(
        'Aktywność zabezpieczona lokalnie. Rozpoczynam zapis na serwerze...',
      );

      await zapiszAktywnoscNaSerwerze();
    } catch (blad) {
      debugPrint('Błąd zatrzymywania aktywności: $blad');

      if (mounted) {
        NotificationService.blad(
          'Wystąpił błąd. Aktywność została zachowana lokalnie, '
          'jeśli udało się wykonać zapis pliku.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => zapisAktywnosciTrwa = false);
      }
    }
  }

  // =====================================================
  // FORMAT CZASU
  // =====================================================

  String formatCzasu() {
    final godziny = czasTrwania ~/ 3600;
    final minuty = (czasTrwania % 3600) ~/ 60;
    final sekundy = czasTrwania % 60;

    return '${godziny.toString().padLeft(2, '0')}:'
        '${minuty.toString().padLeft(2, '0')}:'
        '${sekundy.toString().padLeft(2, '0')}';
  }

  // =====================================================
  // ZAMKNIĘCIE EKRANU
  // =====================================================

  @override
  void dispose() {
    timerSiatkiH3?.cancel();
    timerKontroliGPS?.cancel();
    subskrypcjaGPS?.cancel();
    zegar?.cancel();
    super.dispose();
  }

  // =====================================================
  // INTERFEJS
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final centrumMapy = mojaPozycja ??
        const LatLng(50.0647, 19.9450);

    final bool moznaRozpoczac =
        !aktywnoscTrwa &&
        !zapisAktywnosciTrwa &&
        !jestNiezapisanaAktywnosc &&
        !odtwarzanieLokalnegoZapisu &&
        !sprawdzanieGPS;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Terenowa Gra'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Wyloguj',
            icon: const Icon(Icons.logout),
            onPressed: zapisAktywnosciTrwa
                ? null
                : obsluzWylogowanie,
          ),
        ],
      ),
      body: IndexedStack(
        index: wybranaZakladka,
        children: [
          Column(
            children: [            
              Expanded(
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: kontrolerMapy,
                      options: MapOptions(
                        initialCenter: centrumMapy,
                        initialZoom: 16,
                        onMapReady: () {
                          mapaGotowa = true;

                          if (mojaPozycja != null) {
                            kontrolerMapy.move(mojaPozycja!, 16.0);
                          }

                          zaplanujPobranieSiatkiH3();
                        },
                        onPositionChanged: (camera, hasGesture) {
                          if (hasGesture) {
                            sledzLokalizacje = false;
                          }

                          zaplanujPobranieSiatkiH3();
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'pl.terenowagra.app',
                        ),
                        PolygonLayer(
                          polygons: utworzWielokatyH3(),
                        ),
                        PolylineLayer(
                          polylines: utworzObwodkiTerytoriow(),
                        ),
                        if (trasa.length >= 2)
                          PolylineLayer(
                            polylines: odcinkiTrasy
                                .where((odcinek) => odcinek.length >= 2)
                                .map(
                                  (odcinek) => Polyline(
                                    points: odcinek,
                                    strokeWidth: 5,
                                    color: Colors.blue,
                                  ),
                                )
                                .toList(),
                          ),
                        if (mojaPozycja != null)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: mojaPozycja!,
                                width: 50,
                                height: 50,
                                child: const Icon(
                                  Icons.location_pin,
                                  size: 45,
                                  color: Colors.red,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    // Przycisk otwierający legendę kolorów.
                    Positioned(
                      right: 16,
                      top: 16,
                      child: FloatingActionButton(
                        mini: true,
                        heroTag: 'legenda_kolorow',
                        tooltip: 'Legenda kolorów',
                        onPressed: pokazLegende,
                        child: const Icon(Icons.palette_outlined),
                      ),
                    ),

                    // Przycisk wyświetlający zasady punktacji.
                    Positioned(
                      right: 16,
                      top: 70,
                      child: FloatingActionButton(
                        mini: true,
                        heroTag: 'zasady_punktacji',
                        tooltip: 'Zasady punktacji',
                        onPressed: pokazZasadyPunktacji,
                        child: const Icon(Icons.info_outline),
                      ),
                    ),

                    // Przycisk powrotu do aktualnej lokalizacji.
                    Positioned(
                      right: 16,
                      bottom: 16,
                      child: FloatingActionButton(
                        mini: true,
                        heroTag: 'centruj_lokalizacje',
                        tooltip: 'Wróć do mojej lokalizacji',
                        onPressed: () {
                          sledzLokalizacje = true;

                          if (mojaPozycja != null && mapaGotowa) {
                            kontrolerMapy.move(mojaPozycja!, 16.0);
                          } else {
                            pobierzLokalizacje();
                          }
                        },
                        child: const Icon(Icons.my_location),
                      ),
                    ),
                  ],
                ),
              ),


              if (aktywnoscTrwa && gpsUtracony)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.gps_off, color: Colors.deepOrange),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Utracono sygnał GPS',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Dystans i zdobywanie terenu są wstrzymane. '
                        'Możesz poczekać na sygnał albo zakończyć aktywność.',
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: zapisAktywnosciTrwa
                            ? null
                            : zatrzymajAktywnosc,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('ZAKOŃCZ AKTYWNOŚĆ'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.deepOrange,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

              Container(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            const Text('Dystans'),
                            Text(
                              '${dystans.toStringAsFixed(2)} km',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            const Text('Czas'),
                            Text(
                              formatCzasu(),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        // IconButton(
                        //   tooltip: 'Zasady punktacji',
                        //   onPressed: pokazZasadyPunktacji,
                        //   icon: const Icon(
                        //     Icons.info_outline,
                        //     color: Colors.blue,
                        //     size: 25,
                        //   ),
                        // ),
                      ],
                    ),

                    const SizedBox(height: 15),

                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: zapisAktywnosciTrwa
                            ? null
                            : aktywnoscTrwa
                                ? zatrzymajAktywnosc
                                : moznaRozpoczac
                                    ? rozpocznijAktywnosc
                                    : null,
                        icon: zapisAktywnosciTrwa
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                aktywnoscTrwa
                                    ? Icons.stop
                                    : Icons.play_arrow,
                              ),
                        label: Text(
                          zapisAktywnosciTrwa
                              ? 'ZAPISYWANIE...'
                              : aktywnoscTrwa
                                  ? 'STOP'
                                  : jestNiezapisanaAktywnosc
                                      ? 'AKTYWNOŚĆ OCZEKUJE NA ZAPIS'
                                      : odtwarzanieLokalnegoZapisu
                                          ? 'ODCZYTYWANIE DANYCH...'
                                          : 'START AKTYWNOŚCI',
                        ),
                      ),
                    ),

                    // Przycisk ponawiania pojawia się,
                    // gdy istnieją dane oczekujące na zapis.
                    if (jestNiezapisanaAktywnosc) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.orange.withOpacity(0.5),
                          ),
                        ),
                        child: const Text(
                          'Masz aktywność, której zapis nie został '
                          'zakończony. Dane są przechowywane na urządzeniu.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: zapisAktywnosciTrwa
                              ? null
                              : ponowZapisAktywnosci,
                          icon: const Icon(Icons.refresh),
                          label: const Text('PONÓW ZAPIS'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: zapisAktywnosciTrwa
                              ? null
                              : usunOczekujacaAktywnosc,
                          icon: const Icon(Icons.delete_outline),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                          ),
                          label: const Text('USUŃ OCZEKUJĄCĄ AKTYWNOŚĆ'),
                        ),
                      ),
                    ],

                    const SizedBox(height: 8),

                    OutlinedButton(
                      onPressed: zapisAktywnosciTrwa || sprawdzanieGPS
                          ? null
                          : pobierzLokalizacje,
                      child: Text(
                        sprawdzanieGPS
                            ? 'SPRAWDZANIE GPS...'
                            : 'ODŚWIEŻ LOKALIZACJĘ',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const FriendsScreen(),

          RankingScreen(
            key: const ValueKey('ranking'),
            aktywny: wybranaZakladka == 2,
          ),

          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: wybranaZakladka,
        onDestinationSelected: (int index) {
          setState(() => wybranaZakladka = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Mapa',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Znajomi',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events),
            label: 'Ranking',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

class MiniaturaSkupiskaPainter extends CustomPainter {
  final List<Map<String, dynamic>> komorki;
  final Color kolor;

  MiniaturaSkupiskaPainter({
    required this.komorki,
    required this.kolor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (komorki.isEmpty) return;

    final List<List<Offset>> wielokaty = [];
    final List<Offset> wszystkiePunkty = [];

    for (final komorka in komorki) {
      final vertices = komorka['vertices'] as List;

      final punkty = vertices.map((punkt) {
        final wsp = punkt as List;

        final lng = (wsp[1] as num).toDouble();
        final lat = (wsp[0] as num).toDouble();

        return Offset(lng, -lat);
      }).toList();

      wielokaty.add(punkty);
      wszystkiePunkty.addAll(punkty);
    }

    if (wszystkiePunkty.isEmpty) return;

    final minX = wszystkiePunkty
        .map((p) => p.dx)
        .reduce((a, b) => a < b ? a : b);

    final maxX = wszystkiePunkty
        .map((p) => p.dx)
        .reduce((a, b) => a > b ? a : b);

    final minY = wszystkiePunkty
        .map((p) => p.dy)
        .reduce((a, b) => a < b ? a : b);

    final maxY = wszystkiePunkty
        .map((p) => p.dy)
        .reduce((a, b) => a > b ? a : b);

    final szerokosc = maxX - minX;
    final wysokosc = maxY - minY;

    if (szerokosc == 0 || wysokosc == 0) return;

    const margines = 8.0;

    final dostepnaSzerokosc = size.width - margines * 2;
    final dostepnaWysokosc = size.height - margines * 2;

    final skala = [
      dostepnaSzerokosc / szerokosc,
      dostepnaWysokosc / wysokosc,
    ].reduce((a, b) => a < b ? a : b);

    final przesuniecieX =
        (size.width - szerokosc * skala) / 2;

    final przesuniecieY =
        (size.height - wysokosc * skala) / 2;

    final wypelnienie = Paint()
      ..color = kolor.withOpacity(0.55)
      ..style = PaintingStyle.fill;

    final obrys = Paint()
      ..color = kolor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final wielokat in wielokaty) {
      final path = ui.Path();

      for (int i = 0; i < wielokat.length; i++) {
        final punkt = wielokat[i];

        final x = przesuniecieX +
            (punkt.dx - minX) * skala;

        final y = przesuniecieY +
            (punkt.dy - minY) * skala;

        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      path.close();

      canvas.drawPath(path, wypelnienie);
      canvas.drawPath(path, obrys);
    }
  }

  @override
  bool shouldRepaint(
    covariant MiniaturaSkupiskaPainter oldDelegate,
  ) {
    return oldDelegate.komorki != komorki ||
        oldDelegate.kolor != kolor;
  }
}