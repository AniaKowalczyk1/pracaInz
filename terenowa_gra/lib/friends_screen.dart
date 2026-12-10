import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'public_profile_screen.dart';
import 'activity_details_screen.dart';
import 'friend_activities_screen.dart';
import 'notification_service.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  static const String baseUrl = 'http://10.0.2.2:8081';

  List<Map<String, dynamic>> friends = [];
  bool loading = false;
  String? error;

  final TextEditingController searchController = TextEditingController();

  List<Map<String, dynamic>> searchResults = [];
  bool searching = false;
  String? searchError;
  bool showSearchResults = false;

  List<Map<String, dynamic>> receivedRequests = [];
  bool loadingRequests = false;
  String? requestsError;

  @override
  void initState() {
    super.initState();
    loadFriends();
    loadReceivedRequests();
  }

  Future<void> refreshAll() async {
    await Future.wait([
        loadFriends(),
        loadReceivedRequests(),
    ]);
  }

  @override
    void dispose() {
    searchController.dispose();
    super.dispose();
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

  void openUserProfile(Map<String, dynamic> user) {
    final userId = (user['id'] as num).toInt();

    Navigator.push(
        context,
        MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
            userId: userId,
            isFriend: true,
        ),
        ),
    );
  }

  void openSearchUserProfile(Map<String, dynamic> user) {
    final userId = (user['id'] as num).toInt();
    final status = user['friendshipStatus']?.toString() ?? 'NONE';

    Navigator.push(
        context,
        MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
            userId: userId,
            isFriend: status == 'ACCEPTED',
        ),
        ),
    );
  }

  Future<void> loadReceivedRequests() async {
    if (!mounted) return;

    setState(() {
        loadingRequests = true;
        requestsError = null;
    });

    try {
        final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
            Uri.parse('$baseUrl/api/friends/requests/received'),
            headers: {
            'Authorization': 'Bearer $token',
            },
        ).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode != 200) {
        throw Exception(
            'Błąd pobierania zaproszeń: HTTP ${response.statusCode}',
        );
        }

        final data = jsonDecode(response.body) as List<dynamic>;

        if (!mounted) return;

        setState(() {
        receivedRequests = data
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        });
    } catch (e) {
        if (!mounted) return;

        setState(() {
        requestsError = e.toString();
        });
    } finally {
        if (mounted) {
        setState(() {
            loadingRequests = false;
        });
        }
    }
  }

  Future<void> respondToRequest(
    Map<String, dynamic> request,
    String action,
    ) async {
    final int requestId = (request['id'] as num).toInt();
    final String username =
        request['username'] as String? ?? 'Gracz';

    try {
        final token = await AuthService.getAccessToken();

        if (token == null || token.isEmpty) {
        throw Exception('Brak tokenu logowania.');
        }

        final response = await AuthService.authorizedRequest(
            request: (token) => http.post(
                Uri.parse(
                '$baseUrl/api/friends/requests/$requestId/respond',
                ),
                headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
                },
                body: jsonEncode({
                'action': action,
                }),
            ).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode == 200) {
        if (!mounted) return;

        NotificationService.sukces(
            action == 'ACCEPT'
                ? 'Gracz $username został dodany do znajomych.'
                : 'Odrzucono zaproszenie od gracza $username.',
        );

        await loadReceivedRequests();

        if (action == 'ACCEPT') {
            await loadFriends();
        }
        } else {
        throw Exception(
            'Nie udało się obsłużyć zaproszenia: HTTP ${response.statusCode}'
            '${response.body.isNotEmpty ? ' — ${response.body}' : ''}',
        );
        }
    } catch (e) {
        if (!mounted) return;

        NotificationService.blad(
            'Nie udało się obsłużyć zaproszenia: $e',
        );
    }
  }

  Future<void> loadFriends() async {
    if (!mounted) return;

    setState(() {
        loading = true;
        error = null;
    });

    try {
        final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
            Uri.parse('$baseUrl/api/friends'),
            headers: {
            'Authorization': 'Bearer $token',
            },
        ).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode != 200) {
        throw Exception(
            'Błąd serwera: HTTP ${response.statusCode}',
        );
        }

        final data = jsonDecode(response.body) as List<dynamic>;

        if (!mounted) return;

        setState(() {
        friends = data
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        });
    } catch (e) {
        if (!mounted) return;

        setState(() {
        error = e.toString();
        });
    } finally {
        if (mounted) {
        setState(() {
            loading = false;
        });
        }
    }
  }

  Future<void> searchUsers(String query) async {
    final value = query.trim();

    if (value.length < 2) {
        setState(() {
        searchResults = [];
        searchError = null;
        searching = false;
        showSearchResults = value.isNotEmpty;
        });
        return;
    }

    setState(() {
        searching = true;
        searchError = null;
        showSearchResults = true;
    });

    try {
        final token = await AuthService.getAccessToken();

        if (token == null || token.isEmpty) {
        throw Exception('Brak tokenu logowania.');
        }

        final uri = Uri.parse('$baseUrl/api/users/search').replace(
            queryParameters: {
                'query': value,
                'page': '0',
                'size': '20',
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

        if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List<dynamic> data;

        // Obsługa zarówno listy, jak i odpowiedzi stronicowanej.
        if (decoded is List) {
            data = decoded;
        } else if (decoded is Map && decoded['content'] is List) {
            data = decoded['content'] as List<dynamic>;
        } else {
            throw Exception('Nieprawidłowy format wyników wyszukiwania.');
        }

        if (!mounted) return;

        setState(() {
            searchResults = data
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
        });
        } else {
        throw Exception(
            'Błąd wyszukiwania: HTTP ${response.statusCode}',
        );
        }
    } catch (e) {
        if (!mounted) return;

        setState(() {
        searchError = e.toString();
        searchResults = [];
        });
    } finally {
        if (mounted) {
        setState(() {
            searching = false;
        });
        }
    }
  }
  
  Future<void> sendFriendRequest(
    Map<String, dynamic> user,
    ) async {
    final int userId = (user['id'] as num).toInt();
    final String username = user['username'] as String? ?? 'Gracz';

    try {
        final token = await AuthService.getAccessToken();

        if (token == null || token.isEmpty) {
        throw Exception('Brak tokenu logowania.');
        }

        final response = await AuthService.authorizedRequest(
            request: (token) => http.post(
                Uri.parse('$baseUrl/api/friends/request'),
                headers: {
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
                },
                body: jsonEncode({
                'addresseeId': userId,
                }),
            ).timeout(const Duration(seconds: 15)),
        );

        if (response.statusCode == 201 || response.statusCode == 200) {
        if (!mounted) return;

        NotificationService.sukces(
            'Wysłano zaproszenie do gracza $username.',
        );

        // Odśwież status relacji dla wyników wyszukiwania.
        await searchUsers(searchController.text);
        } else {
        throw Exception(
            'Nie udało się wysłać zaproszenia: HTTP ${response.statusCode}'
            '${response.body.isNotEmpty ? ' — ${response.body}' : ''}',
        );
        }
    } catch (e) {
        if (!mounted) return;

        NotificationService.blad(
            'Nie udało się wysłać zaproszenia: $e',
        );
    }
  }

  Future<void> removeFriend(Map<String, dynamic> friend) async {
    final int friendId = (friend['id'] as num).toInt();
    final String username = friend['username'] as String? ?? 'gracz';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usunąć znajomego?'),
        content: Text('Czy chcesz usunąć gracza $username ze znajomych?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final token = await AuthService.getAccessToken();

      if (token == null || token.isEmpty) {
        throw Exception('Brak tokenu logowania.');
      }

      final response = await AuthService.authorizedRequest(
        request: (token) => http.delete(
            Uri.parse('$baseUrl/api/friends/$friendId'),
            headers: {
            'Authorization': 'Bearer $token',
            },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 204) {
        if (!mounted) return;

        setState(() {
          friends.removeWhere(
            (item) => (item['id'] as num).toInt() == friendId,
          );
        });

        NotificationService.sukces(
            'Usunięto gracza $username ze znajomych.',
        );
      } else {
        throw Exception('Nie udało się usunąć znajomego: HTTP ${response.statusCode}');
      }
    } catch (e) {
      if (!mounted) return;

      NotificationService.blad(
        'Nie udało się usunąć znajomego: $e',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Znajomi'),
        actions: [
            IconButton(
                tooltip: 'Aktywności znajomych',
                icon: const Icon(Icons.directions_run),
                onPressed: () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                    builder: (_) => const FriendActivitiesScreen(),
                    ),
                );
                },
            ),
            IconButton(
                tooltip: 'Odśwież',
                onPressed: loading ? null : refreshAll,
                icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: Column(
        children: [
            Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
                controller: searchController,
                decoration: InputDecoration(
                labelText: 'Szukaj gracza',
                hintText: 'Wpisz nazwę użytkownika',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                    tooltip: 'Wyczyść wyszukiwanie',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                    searchController.clear();

                    setState(() {
                        searchResults = [];
                        searchError = null;
                        searching = false;
                        showSearchResults = false;
                    });
                    },
                ),
                border: const OutlineInputBorder(),
                ),
                onChanged: (value) {
                searchUsers(value);
                },
            ),
            ),

            if (searching)
            const LinearProgressIndicator(),

            if (showSearchResults)
            Expanded(
                child: searchError != null
                    ? Center(child: Text(searchError!))
                    : searchResults.isEmpty && !searching
                        ? const Center(
                            child: Text('Nie znaleziono graczy.'),
                        )
                        : ListView.builder(
                            itemCount: searchResults.length,
                            itemBuilder: (context, index) {
                            final user = searchResults[index];

                            final username =
                                user['username'] as String? ?? 'Gracz';
                            final id = (user['id'] as num).toInt();
                            final avatarUrl = fullAvatarUrl(
                              user['avatarUrl'] as String?,
                            );
                            final status =
                                user['friendshipStatus'] as String? ?? 'NONE';

                            String statusText;
                            Widget? trailing;

                            switch (status) {
                                case 'ACCEPTED':
                                statusText = 'Już jesteście znajomymi';
                                trailing = const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                );
                                break;

                                case 'PENDING_SENT':
                                statusText = 'Zaproszenie wysłane';
                                trailing = const Icon(Icons.hourglass_top);
                                break;

                                case 'PENDING_RECEIVED':
                                statusText = 'Czeka na Twoją odpowiedź';
                                trailing = const Icon(Icons.mark_email_unread);
                                break;

                                default:
                                statusText = 'Nie jesteście znajomymi';
                                trailing = IconButton(
                                    tooltip: 'Dodaj do znajomych',
                                    icon: const Icon(Icons.person_add),
                                    onPressed: () => sendFriendRequest(user),
                                );
                            }

                            return ListTile(
                                onTap: () => openSearchUserProfile(user),
                                leading: CircleAvatar(
                                    backgroundImage:
                                        avatarUrl != null && avatarUrl.isNotEmpty
                                            ? NetworkImage(avatarUrl)
                                            : null,
                                    child: avatarUrl == null || avatarUrl.isEmpty
                                        ? const Icon(Icons.person)
                                        : null,
                                ),
                                title: Text(username),
                                //subtitle: Text('ID: $id • $statusText'),
                                subtitle: Text(statusText),
                                trailing: trailing,
                            );
                            },
                        ),
            )
            else
            Expanded(
                child: loading
                    ? const Center(
                        child: CircularProgressIndicator(),
                    )
                    : error != null
                        ? Center(
                            child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Text(error!),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                onPressed: loadFriends,
                                child: const Text('Spróbuj ponownie'),
                                ),
                            ],
                            ),
                        )
                        : RefreshIndicator(
                            onRefresh: refreshAll,
                            child: ListView(
                            children: [
                                // OTRZYMANE ZAPROSZENIA
                                if (loadingRequests)
                                const LinearProgressIndicator(),

                                if (requestsError != null)
                                ListTile(
                                    title: const Text('Nie udało się pobrać zaproszeń'),
                                    subtitle: Text(requestsError!),
                                    trailing: IconButton(
                                    icon: const Icon(Icons.refresh),
                                    onPressed: loadReceivedRequests,
                                    ),
                                ),

                                if (!loadingRequests &&
                                    requestsError == null &&
                                    receivedRequests.isNotEmpty) ...[
                                Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                                    child: Text(
                                    'Otrzymane zaproszenia (${receivedRequests.length})',
                                    style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                ),

                                ...receivedRequests.map((request) {
                                    final username =
                                        request['username'] as String? ?? 'Gracz';

                                    final avatarUrl = fullAvatarUrl(
                                      request['avatarUrl'] as String?,
                                    );

                                    //final requesterId = (request['requesterId'] as num).toInt();

                                    return ListTile(
                                    leading: CircleAvatar(
                                        backgroundImage:
                                            avatarUrl != null && avatarUrl.isNotEmpty
                                                ? NetworkImage(avatarUrl)
                                                : null,
                                        child: avatarUrl == null || avatarUrl.isEmpty
                                            ? const Icon(Icons.person)
                                            : null,
                                    ),
                                    title: Text(username),
                                    //subtitle: Text('ID: $requesterId'),
                                    trailing: Wrap(
                                        spacing: 4,
                                        children: [
                                        IconButton(
                                            tooltip: 'Akceptuj',
                                            icon: const Icon(
                                            Icons.check_circle,
                                            color: Colors.green,
                                            ),
                                            onPressed: () =>
                                                respondToRequest(request, 'ACCEPT'),
                                        ),
                                        IconButton(
                                            tooltip: 'Odrzuć',
                                            icon: const Icon(
                                            Icons.cancel,
                                            color: Colors.red,
                                            ),
                                            onPressed: () =>
                                                respondToRequest(request, 'REJECT'),
                                        ),
                                        ],
                                    ),
                                    );
                                }),

                                const Divider(),
                                ],

                                // LISTA ZNAJOMYCH
                                Padding(
                                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                                child: Text(
                                    'Twoi znajomi (${friends.length})',
                                    style: Theme.of(context).textTheme.titleMedium,
                                ),
                                ),

                                if (friends.isEmpty)
                                const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(
                                    child: Text('Nie masz jeszcze znajomych.'),
                                    ),
                                )
                                else
                                ...friends.map((friend) {
                                    final username =
                                        friend['username'] as String? ?? 'Gracz';

                                    //final id = (friend['id'] as num).toInt();

                                    final avatarUrl = fullAvatarUrl(
                                      friend['avatarUrl'] as String?,
                                    );

                                    return ListTile(
                                        onTap: () => openUserProfile(friend),

                                        leading: CircleAvatar(
                                            backgroundImage:
                                                avatarUrl != null && avatarUrl.isNotEmpty
                                                    ? NetworkImage(avatarUrl)
                                                    : null,
                                            child: avatarUrl == null || avatarUrl.isEmpty
                                                ? const Icon(Icons.person)
                                                : null,
                                        ),

                                        title: Text(username),
                                        //subtitle: Text('ID: $id'),

                                        trailing: IconButton(
                                            tooltip: 'Usuń znajomego',
                                            icon: const Icon(
                                            Icons.person_remove,
                                            color: Colors.red,
                                            ),
                                            onPressed: () => removeFriend(friend),
                                        ),
                                    );
                                }),
                            ],
                            ),
                        )
            ),
        ],
        ),
    );
  }
}
