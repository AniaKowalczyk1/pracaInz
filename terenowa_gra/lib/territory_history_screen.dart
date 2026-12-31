
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';

class TerritoryHistoryScreen extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> wpisy;

  const TerritoryHistoryScreen({
    super.key,
    required this.title,
    required this.wpisy,
  });

  // ============================================================
  // FORMATOWANIE DATY
  // ============================================================

  String formatDaty(dynamic value) {
    if (value == null) return 'Brak danych';

    final data = DateTime.tryParse(value.toString());

    if (data == null) return 'Błędna data';

    final lokalna = data.toLocal();

    final dzien = lokalna.day.toString().padLeft(2, '0');
    final miesiac = lokalna.month.toString().padLeft(2, '0');
    final rok = lokalna.year;
    final godzina = lokalna.hour.toString().padLeft(2, '0');
    final minuta = lokalna.minute.toString().padLeft(2, '0');

    return '$dzien.$miesiac.$rok, $godzina:$minuta';
  }

  // ============================================================
  // GRUPOWANIE PO AKTYWNOŚCIACH
  // ============================================================

  Map<String, List<Map<String, dynamic>>> grupujPoAktywnosciach() {
    final Map<String, List<Map<String, dynamic>>> grupy = {};

    for (final pole in wpisy) {
      final activityId =
          pole['activityId']?.toString() ?? 'brak-aktywnosci';

      grupy.putIfAbsent(activityId, () => []);
      grupy[activityId]!.add(pole);
    }

    return grupy;
  }

  // ============================================================
  // WIERZCHOŁKI H3
  // ============================================================

  List<LatLng> pobierzWierzcholki(dynamic vertices) {
    if (vertices is! List) return [];

    final punkty = <LatLng>[];

    for (final punkt in vertices) {
      if (punkt is! List || punkt.length < 2) {
        continue;
      }

      final lat = double.tryParse(punkt[0].toString());
      final lng = double.tryParse(punkt[1].toString());

      if (lat == null || lng == null) continue;

      if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        continue;
      }

      punkty.add(LatLng(lat, lng));
    }

    return punkty;
  }

  // ============================================================
  // POJEDYNCZE POLE HISTORII
  // ============================================================

  Widget kartaPola(Map<String, dynamic> pole) {
    final czyAktywne = pole['active'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: czyAktywne
            ? Colors.green.withOpacity(0.06)
            : Colors.orange.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: czyAktywne
              ? Colors.green.withOpacity(0.2)
              : Colors.orange.withOpacity(0.2),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.hexagon,
                  color: czyAktywne ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Pole terytorium',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                Icon(
                  czyAktywne ? Icons.check_circle : Icons.flag,
                  color: czyAktywne ? Colors.green : Colors.orange,
                ),
              ],
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                const Icon(
                  Icons.add_location_alt_outlined,
                  size: 17,
                  color: Colors.green,
                ),
                const SizedBox(width: 7),
                const Text(
                  'Zdobyto:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                Text(
                  formatDaty(pole['claimedAt']),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),

            if (!czyAktywne) ...[
              const SizedBox(height: 7),
              Row(
                children: [
                  const Icon(
                    Icons.flag_outlined,
                    size: 17,
                    color: Colors.orange,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    'Utracono:',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formatDaty(pole['releasedAt']),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 8),

            Align(
              alignment: Alignment.centerRight,
              child: Text(
                czyAktywne ? 'AKTUALNE POLE' : 'POLE UTRACONE',
                style: TextStyle(
                  color: czyAktywne ? Colors.green : Colors.orange,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // LEGENDA
  // ============================================================

  Widget legendaMapy() {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          _elementLegendy(
            Colors.grey,
            Colors.transparent,
            'Siatka H3',
          ),
          _elementLegendy(
            Colors.green,
            Colors.green.withOpacity(0.40),
            'Aktualne pola',
          ),
          _elementLegendy(
            Colors.orange,
            Colors.orange.withOpacity(0.40),
            'Utracone pola',
          ),
        ],
      ),
    );
  }

  Widget _elementLegendy(
    Color obramowanie,
    Color wypelnienie,
    String tekst,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: wypelnienie,
            border: Border.all(
              color: obramowanie,
              width: 1.5,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          tekst,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final grupy = grupujPoAktywnosciach();
    final grupyLista = grupy.entries.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: grupyLista.isEmpty
          ? const Center(
              child: Text('Brak pól do wyświetlenia.'),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: grupyLista.length,
              itemBuilder: (context, index) {
                final pola = grupyLista[index].value;

                final liczbaAktywnych = pola
                    .where((pole) => pole['active'] == true)
                    .length;

                return Card(
                  elevation: 2,
                  margin: const EdgeInsets.only(bottom: 14),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      12,
                      0,
                      12,
                      12,
                    ),

                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.event,
                        color: Colors.blue,
                        size: 25,
                      ),
                    ),

                    title: Text(
                      formatDaty(pola.first['claimedAt']),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.hexagon_outlined,
                            size: 15,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${pola.length} ${pola.length == 1 ? 'pole' : 'pól'}',
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          const Icon(
                            Icons.check_circle_outline,
                            size: 15,
                            color: Colors.green,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '$liczbaAktywnych aktualnych',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ),

                    children: [
                      const Divider(height: 1),

                      // MAPA ROZWIJANA W TYM SAMYM WPISIE
                      _MapaRozwijana(
                        pola: pola,
                        pobierzWierzcholki: pobierzWierzcholki,
                        formatDaty: formatDaty,
                      ),

                      const SizedBox(height: 8),

                      ...pola.map(kartaPola),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

// ============================================================
// ROZWIJANA MAPA Z CAŁĄ SIATKĄ H3
// ============================================================

class _MapaRozwijana extends StatefulWidget {
  final List<Map<String, dynamic>> pola;
  final List<LatLng> Function(dynamic) pobierzWierzcholki;
  final String Function(dynamic) formatDaty;

  const _MapaRozwijana({
    required this.pola,
    required this.pobierzWierzcholki,
    required this.formatDaty,
  });

  @override
  State<_MapaRozwijana> createState() => _MapaRozwijanaState();
}

class _MapaRozwijanaState extends State<_MapaRozwijana> {
  static const String backendUrl = 'http://10.0.2.2:8081';

  final MapController _mapController = MapController();

  List<Map<String, dynamic>> gridCells = [];

  bool mapaWidoczna = false;
  bool loadingGrid = false;

  Timer? gridDebounce;

  int gridRequestId = 0;

  String? ostatniZakresSiatki;

  String? gridError;

  // ============================================================
  // PUNKTY PÓL Z HISTORII
  // ============================================================

  List<LatLng> get punktyHistorii {
    final punkty = <LatLng>[];

    for (final pole in widget.pola) {
      punkty.addAll(
        widget.pobierzWierzcholki(pole['vertices']),
      );
    }

    return punkty;
  }

  // ============================================================
  // OBSŁUGA MAPY
  // ============================================================

  void zaplanujPobranieSiatki(LatLngBounds bounds) {
    gridDebounce?.cancel();

    final requestId = ++gridRequestId;

    gridDebounce = Timer(
      const Duration(milliseconds: 500),
      () {
        pobierzSiatke(bounds, requestId);
      },
    );
  }

  // ============================================================
  // POBIERANIE SIATKI H3 Z BACKENDU
  // ============================================================

  Future<void> pobierzSiatke(
    LatLngBounds bounds,
    int requestId,
  ) async {
    final minLat = bounds.south;
    final maxLat = bounds.north;
    final minLng = bounds.west;
    final maxLng = bounds.east;

    final powierzchnia =
        (maxLat - minLat) * (maxLng - minLng);

    // Takie samo ograniczenie jak w H3Service.
    if (powierzchnia <= 0 || powierzchnia > 0.005) {
      if (!mounted || requestId != gridRequestId) return;

      setState(() {
        gridCells = [];
        loadingGrid = false;
        gridError = 'Przybliż mapę, aby wyświetlić siatkę H3.';
        ostatniZakresSiatki = null;
      });

      return;
    }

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
      if (!mounted || requestId != gridRequestId) return;

      setState(() {
        loadingGrid = true;
        gridError = null;
      });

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
        throw Exception('Nieprawidłowa odpowiedź siatki H3.');
      }

      final cells = (data['cells'] as List)
          .whereType<Map>()
          .map(
            (cell) => Map<String, dynamic>.from(cell),
          )
          .toList();

      if (!mounted || requestId != gridRequestId) return;

      setState(() {
        gridCells = cells;
        loadingGrid = false;
        ostatniZakresSiatki = zakres;
        gridError = null;
      });
    } catch (e) {
      if (!mounted || requestId != gridRequestId) return;

      setState(() {
        loadingGrid = false;
        gridError = 'Nie udało się pobrać siatki H3.';
      });

      debugPrint('Błąd pobierania siatki H3: $e');
    }
  }

  // ============================================================
  // POLIGONY ZWYKŁEJ SIATKI H3
  // ============================================================

  List<Polygon> get poligonySiatki {
    final wynik = <Polygon>[];

    for (final cell in gridCells) {
      final vertices =
          widget.pobierzWierzcholki(cell['vertices']);

      if (vertices.length < 3) continue;

      wynik.add(
        Polygon(
          points: vertices,
          color: Colors.transparent,
          borderColor: Colors.grey.withOpacity(0.75),
          borderStrokeWidth: 1,
        ),
      );
    }

    return wynik;
  }

  // ============================================================
  // POLA Z HISTORII
  // ============================================================

  List<Polygon> get poligonyHistorii {
    final wynik = <Polygon>[];

    for (final pole in widget.pola) {
      final vertices =
          widget.pobierzWierzcholki(pole['vertices']);

      if (vertices.length < 3) continue;

      final aktywne = pole['active'] == true;

      wynik.add(
        Polygon(
          points: vertices,
          color: aktywne
              ? Colors.green.withOpacity(0.40)
              : Colors.orange.withOpacity(0.40),
          borderColor: aktywne
              ? Colors.green
              : Colors.orange,
          borderStrokeWidth: 2,
        ),
      );
    }

    return wynik;
  }

  // ============================================================
  // WIDOK MAPY
  // ============================================================

  Widget mapa() {
    final punkty = punktyHistorii;

    if (punkty.isEmpty) {
      return Container(
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Brak danych geometrycznych dla tych pól.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 230,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(punkty),
                  padding: const EdgeInsets.all(30),
                ),
                minZoom: 10,
                maxZoom: 19,
                keepAlive: true,

                // Pierwsze pobranie siatki.
                onMapReady: () {
                  zaplanujPobranieSiatki(
                    _mapController.camera.visibleBounds,
                  );
                },

                // Ponowne pobranie po przesunięciu lub zoomie.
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
                  userAgentPackageName: 'pl.terenowagra.app',
                ),

                // 1. Cała zwykła siatka H3.
                if (poligonySiatki.isNotEmpty)
                  PolygonLayer(
                    polygons: poligonySiatki,
                  ),

                // 2. Pola z historii nałożone na siatkę.
                if (poligonyHistorii.isNotEmpty)
                  PolygonLayer(
                    polygons: poligonyHistorii,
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

            // Wskaźnik pobierania.
            if (loadingGrid)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      ),
                      SizedBox(width: 7),
                      Text(
                        'Ładowanie siatki',
                        style: TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),

            // Informacja o limicie lub błędzie.
            if (gridError != null && !loadingGrid)
              Positioned(
                left: 8,
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    gridError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ROZWIJANIE I CHOWANIE MAPY
  // ============================================================

  @override
  void dispose() {
    gridDebounce?.cancel();
    gridRequestId++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            icon: Icon(
              mapaWidoczna
                  ? Icons.map
                  : Icons.map_outlined,
            ),
            label: Text(
              mapaWidoczna
                  ? 'Ukryj mapę'
                  : 'Pokaż mapę',
            ),
            onPressed: () {
              setState(() {
                mapaWidoczna = !mapaWidoczna;

                if (!mapaWidoczna) {
                  gridDebounce?.cancel();
                  gridRequestId++;
                }
              });
            },
          ),

          if (mapaWidoczna) ...[
            const SizedBox(height: 10),

            mapa(),

            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _elementLegendy(
                    Colors.grey,
                    Colors.transparent,
                    'Siatka H3',
                  ),
                  _elementLegendy(
                    Colors.green,
                    Colors.green.withOpacity(0.40),
                    'Aktualne pola',
                  ),
                  _elementLegendy(
                    Colors.orange,
                    Colors.orange.withOpacity(0.40),
                    'Utracone pola',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 4),

            Text(
              'Pobrano komórek siatki: ${gridCells.length}',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _elementLegendy(
    Color obramowanie,
    Color wypelnienie,
    String tekst,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            color: wypelnienie,
            border: Border.all(
              color: obramowanie,
              width: 1.5,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          tekst,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
