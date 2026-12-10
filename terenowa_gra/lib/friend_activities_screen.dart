
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'activity_details_screen.dart';
import 'notification_service.dart';

class FriendActivitiesScreen extends StatefulWidget {
  const FriendActivitiesScreen({super.key});

  @override
  State<FriendActivitiesScreen> createState() =>
      _FriendActivitiesScreenState();
}

class _FriendActivitiesScreenState
    extends State<FriendActivitiesScreen> {
  static const String baseUrl = 'http://10.0.2.2:8081';

  final int pageSize = 20;

  List<Map<String, dynamic>> activities = [];

  int page = 0;
  int totalElements = 0;

  bool loading = false;
  bool loadingMore = false;
  String? error;

  bool get hasNext => activities.length < totalElements;

  @override
  void initState() {
    super.initState();
    loadActivities();
  }

  Future<void> loadActivities({bool refresh = false}) async {
    if (loading || loadingMore) return;

    if (refresh) {
      page = 0;
      //activities = [];
      error = null;
    }

    setState(() {
      if (page == 0) {
        loading = true;
      } else {
        loadingMore = true;
      }
      error = null;
    });

    try {
      final uri = Uri.parse(
        '$baseUrl/api/friends/activities',
      ).replace(
        queryParameters: {
          'page': page.toString(),
          'size': pageSize.toString(),
        },
      );

      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać aktywności znajomych '
          '(HTTP ${response.statusCode})',
        );
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map || decoded['items'] is! List) {
        throw Exception('Nieprawidłowa odpowiedź serwera.');
      }

      final items = (decoded['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      if (!mounted) return;

      setState(() {
        if (page == 0) {
          activities = items;
        } else {
          activities.addAll(items);
        }

        totalElements = (decoded['totalElements'] as num?)?.toInt() ?? 0;
        page++;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
      });

      // Powiadomienie tylko wtedy, gdy lista miała już dane.
      if (activities.isNotEmpty) {
        NotificationService.blad(
          'Nie udało się odświeżyć aktywności znajomych.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          loadingMore = false;
        });
      }
    }
  }

  String? fullAvatarUrl(String? avatarUrl) {
    if (avatarUrl == null || avatarUrl.trim().isEmpty) {
      return null;
    }

    if (avatarUrl.startsWith('http://') ||
        avatarUrl.startsWith('https://')) {
      return avatarUrl;
    }

    return '$baseUrl/${avatarUrl.startsWith('/') ? avatarUrl.substring(1) : avatarUrl}';
  }

  String formatDistance(dynamic value) {
    final meters = value is num
        ? value.toDouble()
        : double.tryParse(value.toString()) ?? 0;

    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }

    return '${meters.toStringAsFixed(0)} m';
  }

  String formatDuration(dynamic value) {
    final seconds = (value as num?)?.toInt() ?? 0;

    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;

    if (hours > 0) {
      return '${hours}h ${minutes}min';
    }

    return '${minutes} min';
  }

  String formatDate(dynamic value) {
    if (value == null) return 'Brak daty';

    final tekst = value.toString().trim();

    if (tekst.isEmpty) return 'Brak daty';

    final data = DateTime.tryParse(tekst);

    if (data == null) return 'Brak daty';

    // Konwersja czasu UTC na lokalną strefę urządzenia.
    final lokalna = data.toLocal();

    final dzien = lokalna.day.toString().padLeft(2, '0');
    final miesiac = lokalna.month.toString().padLeft(2, '0');
    final godzina = lokalna.hour.toString().padLeft(2, '0');
    final minuta = lokalna.minute.toString().padLeft(2, '0');

    return '$dzien.$miesiac.${lokalna.year}, $godzina:$minuta';
  }

  void openActivity(Map<String, dynamic> activity) {
    final idValue = activity['id'];

    if (idValue is! num) {
      NotificationService.blad(
        'Nie można otworzyć tej aktywności.',
      );
      return;
    }

    final activityId = idValue.toInt();
    final username = activity['username']?.toString() ?? 'Znajomy';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityDetailsScreen(
          activityId: activityId,
          isFriendActivity: true,
          friendUsername: username,
        ),
      ),
    );
  }

  Widget activityCard(Map<String, dynamic> activity) {
    final username = activity['username']?.toString() ?? 'Znajomy';

    final avatarUrl = fullAvatarUrl(
      activity['avatarUrl']?.toString(),
    );

    final points = (activity['points'] as num?)?.toInt() ?? 0;

    final pace = activity['averagePaceSecondsPerKm'];

    String paceText = '—';

    if (pace is num && pace > 0) {
      final totalSeconds = pace.round();
      final minutes = totalSeconds ~/ 60;
      final seconds = totalSeconds % 60;

      paceText = '$minutes:${seconds.toString().padLeft(2, '0')} min/km';
    }

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openActivity(activity),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundImage: avatarUrl != null
                        ? NetworkImage(avatarUrl)
                        : null,
                    child: avatarUrl == null
                        ? const Icon(Icons.person)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          username,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          formatDate(activity['startTime']),
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),

              const Divider(height: 24),

              Row(
                children: [
                  _stat(
                    Icons.route,
                    formatDistance(activity['distanceMeters']),
                    'Dystans',
                  ),
                  _stat(
                    Icons.timer_outlined,
                    formatDuration(activity['durationSeconds']),
                    'Czas',
                  ),
                  _stat(
                    Icons.stars,
                    '$points',
                    'Punkty',
                  ),
                ],
              ),

              const SizedBox(height: 10),

              Row(
                children: [
                  Icon(
                    Icons.speed,
                    size: 17,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Średnie tempo: $paceText',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 21),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 11,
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
        title: const Text('Aktywności znajomych'),
        actions: [
          IconButton(
            tooltip: 'Odśwież',
            onPressed: loading || loadingMore
                ? null
                : () => loadActivities(refresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading && activities.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : error != null && activities.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error!,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => loadActivities(refresh: true),
                          child: const Text('Spróbuj ponownie'),
                        ),
                      ],
                    ),
                  ),
                )
              : activities.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Twoi znajomi nie mają jeszcze zakończonych aktywności.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        await loadActivities(refresh: true);
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              'Aktywności (${activities.length} z $totalElements)',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),

                          ...activities.map(activityCard),

                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                error!,
                                textAlign: TextAlign.center,
                              ),
                            ),

                          if (hasNext)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: loadingMore
                                    ? const CircularProgressIndicator()
                                    : OutlinedButton.icon(
                                        onPressed: () => loadActivities(),
                                        icon: const Icon(Icons.expand_more),
                                        label: const Text('Pokaż więcej'),
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
    );
  }
}
