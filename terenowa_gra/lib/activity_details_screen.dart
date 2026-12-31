import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';

class ActivityDetailsScreen extends StatefulWidget {
  final int activityId;
  final bool isFriendActivity;
  final String? friendUsername;

  const ActivityDetailsScreen({
    super.key,
    required this.activityId,
    this.isFriendActivity = false,
    this.friendUsername,
  });

  @override
  State<ActivityDetailsScreen> createState() =>
      _ActivityDetailsScreenState();
}

class _ActivityDetailsScreenState extends State<ActivityDetailsScreen> {
  static const String backendUrl = 'http://10.0.2.2:8081';

  final MapController _mapController = MapController();

  Map<String, dynamic>? activity;

  bool loading = true;
  bool loadingGrid = false;

  String? errorMessage;

  List<Map<String, dynamic>> gridCells = [];

  Timer? gridDebounce;

  int gridRequestId = 0;

  String? ostatniZakresSiatki;

  @override
  void initState() {
    super.initState();
    pobierzSzczegoly();
  }

  @override
  void dispose() {
    gridDebounce?.cancel();
    gridRequestId++;
    super.dispose();
  }

  // ============================================================
  // POBIERANIE SZCZEGÓŁÓW WYPRAWY
  // ============================================================

  Future<void> pobierzSzczegoly() async {
    setState(() {
      loading = true;
      errorMessage = null;
      gridCells = [];
      loadingGrid = false;
      ostatniZakresSiatki = null;
    });

    gridDebounce?.cancel();
    gridRequestId++;

    try {
      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse(
            widget.isFriendActivity
                ? '$backendUrl/api/friends/activities/${widget.activityId}'
                : '$backendUrl/api/activity-history/${widget.activityId}',
          ),
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać szczegółów wyprawy '
          '(HTTP ${response.statusCode})',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic>) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      if (!mounted) return;

      setState(() {
        activity = data;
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

  // ============================================================
  // DYNAMICZNE POBIERANIE SIATKI H3
  // ============================================================

  void zaplanujPobranieSiatki(LatLngBounds bounds) {
    gridDebounce?.cancel();

    // Unieważniamy poprzednie zapytanie już w chwili,
    // gdy użytkownik zmienia obszar mapy.
    final requestId = ++gridRequestId;

    gridDebounce = Timer(
      const Duration(milliseconds: 500),
      () {
        pobierzSiatke(bounds, requestId);
      },
    );
  }

  Future<void> pobierzSiatke(
    LatLngBounds bounds,
    int requestId,
  ) async {
    final minLat = bounds.south;
    final maxLat = bounds.north;
    final minLng = bounds.west;
    final maxLng = bounds.east;

    // Backend ma limit powierzchni 0.005 stopnia².
    final powierzchnia =
        (maxLat - minLat) * (maxLng - minLng);

    if (powierzchnia <= 0 || powierzchnia > 0.005) {
      if (!mounted || requestId != gridRequestId) return;

      setState(() {
        gridCells = [];
        loadingGrid = false;
        ostatniZakresSiatki = null;
      });

      debugPrint(
        'Obszar mapy jest za duży. Przybliż mapę, '
        'aby wyświetlić siatkę H3.',
      );

      return;
    }

    // Zaokrąglenie ogranicza niepotrzebne zapytania
    // przy bardzo niewielkich zmianach położenia mapy.
    final zakres = [
      minLat.toStringAsFixed(5),
      minLng.toStringAsFixed(5),
      maxLat.toStringAsFixed(5),
      maxLng.toStringAsFixed(5),
    ].join('_');

    if (zakres == ostatniZakresSiatki) {
      return;
    }

    try {
      if (mounted && requestId == gridRequestId) {
        setState(() {
          loadingGrid = true;
        });
      }

      final uri = Uri.parse(
        '$backendUrl/api/activities/territory/grid',
      ).replace(
        queryParameters: {
          'minLat': minLat.toStringAsFixed(7),
          'minLng': minLng.toStringAsFixed(7),
          'maxLat': maxLat.toStringAsFixed(7),
          'maxLng': maxLng.toStringAsFixed(7),
        },
      );

      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 20)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać siatki H3 '
          '(HTTP ${response.statusCode})',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic> ||
          data['cells'] is! List) {
        throw Exception(
          'Nieprawidłowa odpowiedź siatki H3.',
        );
      }

      final cells = (data['cells'] as List)
          .whereType<Map>()
          .map(
            (cell) => Map<String, dynamic>.from(cell),
          )
          .toList();

      if (!mounted || requestId != gridRequestId) {
        return;
      }

      setState(() {
        gridCells = cells;
        loadingGrid = false;
        ostatniZakresSiatki = zakres;
      });

    } catch (e) {
      if (!mounted || requestId != gridRequestId) {
        return;
      }

      setState(() {
        loadingGrid = false;
      });

      debugPrint('Błąd pobierania siatki H3: $e');
    }
  }

  // ============================================================
  // FORMATOWANIE DANYCH
  // ============================================================

  int liczba(dynamic value) {
    if (value == null) return 0;

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value.toString()) ?? 0;
  }

  String formatDystansu(dynamic value) {
    final metry = value is num
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0;

    if (metry >= 1000) {
      return '${(metry / 1000).toStringAsFixed(2)} km';
    }

    return '${metry.toStringAsFixed(0)} m';
  }

  String formatCzasu(dynamic value) {
    final sekundy = liczba(value);

    final godziny = sekundy ~/ 3600;
    final minuty = (sekundy % 3600) ~/ 60;
    final pozostaleSekundy = sekundy % 60;

    if (godziny > 0) {
      return '${godziny}h ${minuty}min';
    }

    if (minuty > 0) {
      return '${minuty}min ${pozostaleSekundy}s';
    }

    return '${pozostaleSekundy}s';
  }

  String formatDaty(dynamic value) {
    if (value == null) return 'Brak danych';

    final tekst = value.toString().trim();

    if (tekst.isEmpty) return 'Brak danych';

    final data = DateTime.tryParse(tekst);

    if (data == null) return 'Brak danych';

    // Konwersja UTC na lokalną strefę czasową urządzenia.
    final lokalna = data.toLocal();

    final dzien = lokalna.day.toString().padLeft(2, '0');
    final miesiac = lokalna.month.toString().padLeft(2, '0');
    final rok = lokalna.year;

    final godzina = lokalna.hour.toString().padLeft(2, '0');
    final minuta = lokalna.minute.toString().padLeft(2, '0');

    return '$dzien.$miesiac.$rok, $godzina:$minuta';
  }

  // ============================================================
  // DANE TRASY I ZDOBYTYCH KOMÓREK
  // ============================================================

  List<Map<String, dynamic>> get punktyTrasy {
    final route = activity?['route'];

    if (route is! List) return [];

    return route
        .whereType<Map>()
        .map(
          (point) => Map<String, dynamic>.from(point),
        )
        .toList();
  }

  List<Map<String, dynamic>> get zdobyteKomorki {
    final cells = activity?['capturedCells'];

    if (cells is! List) return [];

    return cells
        .whereType<Map>()
        .map(
          (cell) => Map<String, dynamic>.from(cell),
        )
        .toList();
  }

  LatLng? punktGPS(Map<String, dynamic> point) {
    final latitude = point['latitude'];
    final longitude = point['longitude'];

    if (latitude is! num || longitude is! num) {
      return null;
    }

    return LatLng(
      latitude.toDouble(),
      longitude.toDouble(),
    );
  }

  
  List<Polyline> utworzOdcinkiTrasy(
    List<Map<String, dynamic>> points,
  ) {
    final Map<int, List<LatLng>> segmenty = {};

    for (final point in points) {
      final gps = punktGPS(point);

      if (gps == null) continue;

      final int segmentNumber =
          (point['segmentNumber'] as num?)?.toInt() ?? 0;

      segmenty.putIfAbsent(
        segmentNumber,
        () => <LatLng>[],
      ).add(gps);
    }

    return segmenty.values
        .where((odcinek) => odcinek.length >= 2)
        .map<Polyline>(
          (odcinek) => Polyline(
            points: odcinek,
            strokeWidth: 5,
            color: Colors.blue,
          ),
        )
        .toList();
  }


  List<LatLng> wierzcholkiKomorki(
    Map<String, dynamic> cell,
  ) {
    final vertices = cell['vertices'];

    if (vertices is! List) return [];

    final points = <LatLng>[];

    for (final vertex in vertices) {
      if (vertex is! List || vertex.length < 2) {
        continue;
      }

      final latitude = vertex[0];
      final longitude = vertex[1];

      if (latitude is! num || longitude is! num) {
        continue;
      }

      points.add(
        LatLng(
          latitude.toDouble(),
          longitude.toDouble(),
        ),
      );
    }

    return points;
  }

  List<LatLng> get wszystkiePunktyMapy {
    final points = <LatLng>[];

    for (final point in punktyTrasy) {
      final gps = punktGPS(point);

      if (gps != null) {
        points.add(gps);
      }
    }

    for (final cell in zdobyteKomorki) {
      points.addAll(
        wierzcholkiKomorki(cell),
      );
    }

    return points;
  }

  // ============================================================
  // WIDGET POJEDYNCZEGO PARAMETRU
  // ============================================================

  Widget parametr(
    IconData icon,
    String value,
    String label,
  ) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 24),
          const SizedBox(height: 7),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // MAPA WYPRAWY
  // ============================================================

  Widget mapaWyprawy() {
    final route = punktyTrasy
        .map(punktGPS)
        .whereType<LatLng>()
        .toList();

    final gridPolygons = <Polygon>[];
    final capturedPolygons = <Polygon>[];

    // Zwykła siatka H3.
    for (final cell in gridCells) {
      final vertices = wierzcholkiKomorki(cell);

      if (vertices.length >= 3) {
        gridPolygons.add(
          Polygon(
            points: vertices,
            color: Colors.transparent,
            borderColor: Colors.grey.withOpacity(0.65),
            borderStrokeWidth: 1,
          ),
        );
      }
    }

    // Pola zdobyte podczas konkretnej wyprawy.
    for (final cell in zdobyteKomorki) {
      final vertices = wierzcholkiKomorki(cell);

      if (vertices.length >= 3) {
        capturedPolygons.add(
          Polygon(
            points: vertices,
            color: Colors.deepPurple.withOpacity(0.35),
            borderColor: Colors.deepPurple,
            borderStrokeWidth: 2,
          ),
        );
      }
    }

    final allPoints = wszystkiePunktyMapy;

    if (allPoints.isEmpty) {
      return Container(
        height: 220,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.10),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.map_outlined, size: 45),
            SizedBox(height: 10),
            Text('Brak danych GPS dla tej wyprawy.'),
          ],
        ),
      );
    }

    final bounds = LatLngBounds.fromPoints(allPoints);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 380,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: bounds,
                  padding: const EdgeInsets.all(40),
                ),

                // Pierwsze pobranie po uruchomieniu mapy.
                onMapReady: () {
                  zaplanujPobranieSiatki(
                    _mapController.camera.visibleBounds,
                  );
                },

                // Aktualizacja po zmianie widoku mapy.
                onMapEvent: (event) {
                  zaplanujPobranieSiatki(
                    event.camera.visibleBounds,
                  );
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName:
                      'com.example.terenowa_gra',
                ),

                // Zwykła siatka H3.
                if (gridPolygons.isNotEmpty)
                  PolygonLayer(
                    polygons: gridPolygons,
                  ),

                // Pola zdobyte podczas wyprawy.
                if (capturedPolygons.isNotEmpty)
                  PolygonLayer(
                    polygons: capturedPolygons,
                  ),

                // Trasa GPS.
                if (route.length >= 2)
                  PolylineLayer(
                    polylines: utworzOdcinkiTrasy(punktyTrasy),
                  ),

                // Start i koniec trasy.
                MarkerLayer(
                  markers: [
                    if (route.isNotEmpty)
                      Marker(
                        point: route.first,
                        width: 38,
                        height: 38,
                        child: const Icon(
                          Icons.play_circle_fill,
                          color: Colors.green,
                          size: 35,
                        ),
                      ),

                    if (route.length > 1)
                      Marker(
                        point: route.last,
                        width: 38,
                        height: 38,
                        child: const Icon(
                          Icons.flag,
                          color: Colors.red,
                          size: 32,
                        ),
                      ),
                  ],
                ),

                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution(
                      'OpenStreetMap contributors',
                    ),
                  ],
                ),
              ],
            ),

            // Wskaźnik pobierania siatki.
            if (loadingGrid)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Ładowanie siatki',
                        style: TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // LEGENDA MAPY
  // ============================================================

  Widget legendaMapy() {
    return Wrap(
      spacing: 18,
      runSpacing: 12,
      children: [
        // Zwykła siatka.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 16,
              decoration: BoxDecoration(
                color: Colors.transparent,
                border: Border.all(
                  color: Colors.grey,
                  width: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 7),
            const Text('Siatka pól'),
          ],
        ),

        // Zdobyte pola.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 16,
              decoration: BoxDecoration(
                color: Colors.deepPurple.withOpacity(0.35),
                border: Border.all(
                  color: Colors.deepPurple,
                  width: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 7),
            const Text(
              'Nowe pola zdobyte podczas wyprawy',
            ),
          ],
        ),

        // Trasa GPS.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 4,
              color: Colors.blue,
            ),
            const SizedBox(width: 7),
            const Text('Trasa GPS'),
          ],
        ),

        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.play_circle_fill,
              color: Colors.green,
              size: 19,
            ),
            SizedBox(width: 5),
            Text('Start'),
          ],
        ),

        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.flag,
              color: Colors.red,
              size: 19,
            ),
            SizedBox(width: 5),
            Text('Koniec'),
          ],
        ),
      ],
    );
  }

  // ============================================================
  // GŁÓWNA ZAWARTOŚĆ EKRANU
  // ============================================================

  Widget zawartosc() {
    final data = activity!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Wyprawa',
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),

        const SizedBox(height: 6),

        Text(
          formatDaty(data['startTime']),
          style: TextStyle(
            color: Colors.grey.shade600,
          ),
        ),

        const SizedBox(height: 18),

        // Parametry wyprawy.
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 20,
              horizontal: 8,
            ),
            child: Row(
              children: [
                parametr(
                  Icons.route,
                  formatDystansu(data['distanceMeters']),
                  'Dystans',
                ),
                parametr(
                  Icons.timer_outlined,
                  formatCzasu(data['durationSeconds']),
                  'Czas',
                ),
                parametr(
                  Icons.stars,
                  '${liczba(data['points'])}',
                  'Punkty',
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 22),

        // Mapa.
        Row(
          children: [
            const Icon(Icons.map_outlined),
            const SizedBox(width: 8),
            Text(
              'Mapa wyprawy',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        mapaWyprawy(),

        const SizedBox(height: 12),

        legendaMapy(),

        const SizedBox(height: 22),

        // Zdobyte pola.
        Row(
          children: [
            const Icon(Icons.hexagon_outlined),
            const SizedBox(width: 8),
            Text(
              'Zdobyte pola',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(
                  Icons.grid_4x4,
                  size: 30,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'Liczba zdobytych komórek: '
                    '${zdobyteKomorki.length}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
         title: Text(
            widget.isFriendActivity
                ? 'Wyprawa: ${widget.friendUsername ?? 'Znajomy'}'
                : 'Szczegóły wyprawy',
        ),
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 45,
                          color: Colors.red,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          errorMessage!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: pobierzSzczegoly,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Spróbuj ponownie'),
                        ),
                      ],
                    ),
                  ),
                )
              : activity == null
                  ? const Center(
                      child: Text('Brak danych wyprawy.'),
                    )
                  : zawartosc(),
    );
  }
}
