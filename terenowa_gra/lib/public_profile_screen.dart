import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'activity_details_screen.dart';
import 'notification_service.dart';
import 'territory_history_screen.dart';

class PublicProfileScreen extends StatefulWidget {
  final int userId;
  final bool isFriend;

  const PublicProfileScreen({
    super.key,
    required this.userId,
    this.isFriend = false,
  });

  @override
  State<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  static const String backendUrl = 'http://10.0.2.2:8081';

  Map<String, dynamic>? profileData;
  bool loading = true;
  String? errorMessage;

  List<dynamic> friendActivities = [];
  bool loadingActivities = false;
  String? activitiesError;
  int activitiesPage = 0;
  bool activitiesHasNext = false;

  // HISTORIA TERYTORIUM ZNAJOMEGO
  List<Map<String, dynamic>> friendTerritoryHistory = [];

  int wszystkieZdobycia = 0;
  int aktywnePola = 0;
  int utraconePola = 0;

  bool loadingTerritoryHistory = false;
  String? territoryHistoryError;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    if (!mounted) return;

    final mialoDane = profileData != null;

    setState(() {
      if (!mialoDane) {
        loading = true;
      }
      errorMessage = null;
    });

    try {
      final endpoint = widget.isFriend
          ? 'friend-profile'
          : 'profile';

      final uri = Uri.parse(
        '$backendUrl/api/users/${widget.userId}/$endpoint',
      );

      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 403) {
        throw Exception(
          'Ostatnia aktywność jest dostępna tylko dla znajomych.',
        );
      }

      if (response.statusCode == 404) {
        throw Exception('Nie znaleziono profilu gracza.');
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać profilu (HTTP ${response.statusCode})',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic>) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      if (!mounted) return;

      setState(() {
        profileData = data;
        loading = false;
      });

      if (widget.isFriend) {
        loadFriendActivities();
        loadFriendTerritoryHistory();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = mialoDane
            ? null
            : e.toString().replaceFirst('Exception: ', '');
        loading = false;
      });

      if (mialoDane) {
        NotificationService.blad(
          'Nie udało się odświeżyć profilu gracza.',
        );
      }
    }
  }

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

  String? pelnyAvatarUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;

    final uri = Uri.tryParse(url);

    if (uri != null && uri.hasScheme) {
      return url;
    }

    return '$backendUrl${url.startsWith('/') ? '' : '/'}$url';
  }

  Future<void> loadFriendActivities({bool loadMore = false}) async {
    if (!widget.isFriend || loadingActivities) return;

    if (loadMore && !activitiesHasNext) return;

    if (!loadMore) {
      activitiesPage = 0;
      activitiesHasNext = false;
    }

    final page = loadMore ? activitiesPage + 1 : 0;

    setState(() {
      loadingActivities = true;
      activitiesError = null;
    });

    try {
      final uri = Uri.parse(
        '$backendUrl/api/friends/activities/user/${widget.userId}?page=$page&size=10',
      );

      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 403) {
        throw Exception(
          'Historia aktywności jest dostępna tylko dla znajomych.',
        );
      }

      if (response.statusCode == 404) {
        throw Exception('Nie znaleziono aktywności znajomego.');
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Błąd pobierania aktywności: HTTP ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic>) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      final items = data['items'];

      if (items is! List) {
        throw Exception('Brak listy aktywności w odpowiedzi serwera.');
      }

      if (!mounted) return;

      setState(() {
        if (loadMore) {
          friendActivities.addAll(items);
        } else {
          friendActivities = items;
        }

        activitiesPage = liczba(data['page']);
        activitiesHasNext = data['hasNext'] == true;
        loadingActivities = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        activitiesError = e.toString().replaceFirst('Exception: ', '');
        loadingActivities = false;
      });
    }
  }

  // =====================================================
  // POBIERANIE HISTORII TERYTORIUM ZNAJOMEGO
  // =====================================================

  Future<void> loadFriendTerritoryHistory() async {
    if (!widget.isFriend || loadingTerritoryHistory) return;

    setState(() {
      loadingTerritoryHistory = true;
      territoryHistoryError = null;
    });

    try {
      final uri = Uri.parse(
        '$backendUrl/api/activities/territory/user/${widget.userId}/history',
      );

      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 403) {
        throw Exception(
          'Historia terytorium jest dostępna tylko dla znajomych.',
        );
      }

      if (response.statusCode == 404) {
        throw Exception(
          'Nie znaleziono gracza lub nie masz dostępu do jego historii.',
        );
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Błąd pobierania historii terytorium: HTTP ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic> || data['history'] is! List) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      final noweWpisy = (data['history'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        friendTerritoryHistory = noweWpisy;

        wszystkieZdobycia = liczba(data['totalClaims']);
        aktywnePola = liczba(data['activeClaims']);
        utraconePola = liczba(data['lostClaims']);

        loadingTerritoryHistory = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        territoryHistoryError =
            e.toString().replaceFirst('Exception: ', '');
        loadingTerritoryHistory = false;
      });
    }
  }

  // =====================================================
  // STATYSTYKI
  // =====================================================

  Widget statystyka({
    required IconData ikona,
    required String wartosc,
    required String opis,
    required Color kolor,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ikona, size: 28, color: kolor),
            const SizedBox(height: 8),
            Text(
              wartosc,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              opis,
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

  Widget pozycjaRankingu(String nazwa, dynamic pozycja) {
    final numer = liczba(pozycja);

    return ListTile(
      leading: const Icon(Icons.emoji_events_outlined),
      title: Text(nazwa),
      trailing: Text(
        numer > 0 ? '$numer. miejsce' : 'Brak pozycji',
        style: const TextStyle(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // =====================================================
  // HISTORIA AKTYWNOŚCI ZNAJOMEGO
  // =====================================================

  Widget _buildFriendActivities() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Historia aktywności',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 12),

            if (loadingActivities && friendActivities.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (activitiesError != null && friendActivities.isEmpty)
              Column(
                children: [
                  Text(
                    activitiesError!,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => loadFriendActivities(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Spróbuj ponownie'),
                  ),
                ],
              )
            else if (friendActivities.isEmpty)
              const Text(
                'Ten gracz nie ma jeszcze zakończonych aktywności.',
              )
            else ...[
              ...friendActivities.map((activity) {
                if (activity is! Map<String, dynamic>) {
                  return const SizedBox.shrink();
                }

                final id = liczba(activity['id']);
                final dystans =
                    (activity['distanceMeters'] as num?)?.toDouble() ?? 0;
                final czas = liczba(activity['durationSeconds']);
                final punkty = liczba(activity['points']);

                final startTime = activity['startTime']?.toString();
                final data = startTime != null
                    ? DateTime.tryParse(startTime)?.toLocal()
                    : null;

                final dataText = data != null
                    ? '${data.day.toString().padLeft(2, '0')}.'
                        '${data.month.toString().padLeft(2, '0')}.'
                        '${data.year} '
                        '${data.hour.toString().padLeft(2, '0')}:'
                        '${data.minute.toString().padLeft(2, '0')}'
                    : 'Brak daty';

                final godziny = czas ~/ 3600;
                final minuty = (czas % 3600) ~/ 60;

                final czasText = godziny > 0
                    ? '$godziny godz. $minuty min'
                    : '$minuty min';

                final tempo = activity['averagePaceSecondsPerKm'];

                String tempoText = '';

                if (tempo is num && tempo > 0) {
                  final min = tempo.toInt() ~/ 60;
                  final sec = tempo.toInt() % 60;
                  tempoText =
                      '$min:${sec.toString().padLeft(2, '0')} min/km';
                }

                return Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        child: Icon(Icons.directions_walk),
                      ),
                      title: Text(
                        formatDystansu(dystans.round()),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(dataText),
                          const SizedBox(height: 3),
                          Text(
                            '$czasText • $punkty pkt'
                            '${tempoText.isNotEmpty ? ' • $tempoText' : ''}',
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: id > 0
                          ? () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ActivityDetailsScreen(
                                    activityId: id,
                                    isFriendActivity: true,
                                    friendUsername:
                                        profileData?['profile']?['username']
                                            ?.toString(),
                                  ),
                                ),
                              );
                            }
                          : null,
                    ),
                    const Divider(height: 1),
                  ],
                );
              }),

              if (loadingActivities)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                ),

              if (!loadingActivities && activitiesHasNext)
                Center(
                  child: TextButton.icon(
                    onPressed: () => loadFriendActivities(loadMore: true),
                    icon: const Icon(Icons.expand_more),
                    label: const Text('Pokaż więcej'),
                  ),
                ),

              if (activitiesError != null)
                Text(
                  activitiesError!,
                  style: const TextStyle(color: Colors.red),
                ),
            ],
          ],
        ),
      ),
    );
  }

  // =====================================================
  // KAFELEK HISTORII TERYTORIUM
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

  // =====================================================
  // HISTORIA TERYTORIUM ZNAJOMEGO
  // =====================================================

  Widget _buildFriendTerritoryHistory() {
    final aktualne = friendTerritoryHistory
        .where((wpis) => wpis['active'] == true)
        .toList();

    final utracone = friendTerritoryHistory
        .where((wpis) => wpis['active'] != true)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 12, top: 8),
          child: Row(
            children: [
              Icon(Icons.hexagon, size: 21),
              SizedBox(width: 8),
              Text(
                'Historia terytorium',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),

        if (loadingTerritoryHistory &&
            friendTerritoryHistory.isEmpty)
          const Padding(
            padding: EdgeInsets.all(25),
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )

        else if (territoryHistoryError != null &&
            friendTerritoryHistory.isEmpty)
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
                    territoryHistoryError!,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: loadFriendTerritoryHistory,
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
                wpisy: friendTerritoryHistory,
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

          if (territoryHistoryError != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                territoryHistoryError!,
                style: const TextStyle(color: Colors.red),
              ),
            ),

          // Align(
          //   alignment: Alignment.centerRight,
          //   child: TextButton.icon(
          //     onPressed: loadingTerritoryHistory
          //         ? null
          //         : loadFriendTerritoryHistory,
          //     icon: const Icon(Icons.refresh),
          //     label: const Text('Odśwież'),
          //   ),
          // ),
        ],
      ],
    );
  }

  // =====================================================
  // OSTATNIA AKTYWNOŚĆ
  // =====================================================

  Widget _buildLastActivity() {
    final activity = profileData?['lastActivity'];

    if (activity == null || activity is! Map<String, dynamic>) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'Ostatnia aktywność',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 12),
              Text('Brak zarejestrowanej aktywności.'),
            ],
          ),
        ),
      );
    }

    final dystans = (activity['distanceMeters'] as num?)?.toDouble() ?? 0;
    final czas = liczba(activity['durationSeconds']);
    final punkty = liczba(activity['points']);

    final godziny = czas ~/ 3600;
    final minuty = (czas % 3600) ~/ 60;
    final sekundy = czas % 60;

    final czasText = godziny > 0
        ? '${godziny} godz. ${minuty} min'
        : minuty > 0
            ? '${minuty} min ${sekundy} sek'
            : '$sekundy sek';

    final startTime = activity['startTime']?.toString();
    final data = startTime != null
        ? DateTime.tryParse(startTime)?.toLocal()
        : null;

    final dataText = data != null
        ? '${data.day.toString().padLeft(2, '0')}.'
            '${data.month.toString().padLeft(2, '0')}.'
            '${data.year} '
            '${data.hour.toString().padLeft(2, '0')}:'
            '${data.minute.toString().padLeft(2, '0')}'
        : null;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ostatnia aktywność',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            if (dataText != null) ...[
              const SizedBox(height: 6),
              Text(
                dataText,
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 13,
                ),
              ),
            ],

            const SizedBox(height: 16),

            Row(
              children: [
                const Icon(Icons.route, color: Colors.blue),
                const SizedBox(width: 10),
                const Text('Dystans'),
                const Spacer(),
                Text(
                  formatDystansu(dystans.round()),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                const Icon(Icons.timer, color: Colors.green),
                const SizedBox(width: 10),
                const Text('Czas trwania'),
                const Spacer(),
                Text(
                  czasText,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                const Icon(Icons.stars, color: Colors.amber),
                const SizedBox(width: 10),
                const Text('Zdobyte punkty'),
                const Spacer(),
                Text(
                  '$punkty',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // EKRAN PROFILU
  // =====================================================

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profil gracza')),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profil gracza')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 48,
                  color: Colors.red,
                ),
                const SizedBox(height: 12),
                Text(
                  errorMessage!,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: loadProfile,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Spróbuj ponownie'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final profile =
        profileData?['profile'] as Map<String, dynamic>? ?? {};
    final statistics =
        profileData?['statistics'] as Map<String, dynamic>? ?? {};
    final ranking =
        profileData?['ranking'] as Map<String, dynamic>? ?? {};

    final username = profile['username']?.toString() ?? 'Gracz';

    final avatarUrl = pelnyAvatarUrl(
      profile['avatarUrl']?.toString(),
    );

    final punkty = liczba(statistics['totalPoints']);
    final dystans = liczba(statistics['totalDistanceMeters']);
    final aktywnosci = liczba(statistics['activitiesCount']);
    final terytoria = liczba(statistics['territoriesOwned']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil gracza'),
      ),
      body: RefreshIndicator(
        onRefresh: loadProfile,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // PODSTAWOWE INFORMACJE
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 53,
                      backgroundImage: avatarUrl != null
                          ? NetworkImage(avatarUrl)
                          : null,
                      child: avatarUrl == null
                          ? const Icon(Icons.person, size: 55)
                          : null,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      username,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // STATYSTYKI
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Statystyki gracza',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.35,
              children: [
                statystyka(
                  ikona: Icons.stars,
                  wartosc: '$punkty',
                  opis: 'Zdobyte punkty',
                  kolor: Colors.amber,
                ),
                statystyka(
                  ikona: Icons.route,
                  wartosc: formatDystansu(dystans),
                  opis: 'Przebyty dystans',
                  kolor: Colors.blue,
                ),
                statystyka(
                  ikona: Icons.directions_walk,
                  wartosc: '$aktywnosci',
                  opis: 'Aktywności',
                  kolor: Colors.green,
                ),
                statystyka(
                  ikona: Icons.flag,
                  wartosc: '$terytoria',
                  opis: 'Zdobyte terytoria',
                  kolor: Colors.deepPurple,
                ),
              ],
            ),

            const SizedBox(height: 20),

            // RANKING
            const Text(
              'Pozycja w rankingu',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Card(
              child: Column(
                children: [
                  pozycjaRankingu(
                    'Ranking ogólny',
                    ranking['overallPosition'],
                  ),
                  const Divider(height: 1),
                  pozycjaRankingu(
                    'Ranking tygodniowy',
                    ranking['weeklyPosition'],
                  ),
                  const Divider(height: 1),
                  pozycjaRankingu(
                    'Ranking wśród znajomych',
                    ranking['friendsOverallPosition'],
                  ),
                  const Divider(height: 1),
                  pozycjaRankingu(
                    'Ranking tygodniowy znajomych',
                    ranking['friendsWeeklyPosition'],
                  ),
                ],
              ),
            ),

            if (widget.isFriend) ...[
              const SizedBox(height: 24),

              // HISTORIA TERYTORIUM – TAK SAMO JAK NA WŁASNYM PROFILU
              _buildFriendTerritoryHistory(),

              const SizedBox(height: 20),

              _buildLastActivity(),

              const SizedBox(height: 16),

              _buildFriendActivities(),
            ],
          ],
        ),
      ),
    );
  }
}