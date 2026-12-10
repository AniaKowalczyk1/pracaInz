import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'public_profile_screen.dart';
import 'notification_service.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _searchController =
      TextEditingController();

  Timer? _debounce;

  List<Map<String, dynamic>> _users = [];

  bool _loading = false;
  String? _error;
  int _searchVersion = 0;

  // Adres backendu zgodny z konfiguracją emulatora Androida.
  static const String _baseUrl = 'http://10.0.2.2:8081';


  void _onSearchChanged(String value) {
    _debounce?.cancel();

    final query = value.trim();

    if (query.isEmpty) {
      setState(() {
        _users = [];
        _error = null;
        _loading = false;
      });
      return;
    }

    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => _searchUsers(query),
    );
  }

  Future<void> _searchUsers(String query) async {
    final version = ++_searchVersion;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final List<Map<String, dynamic>> results;

      if (RegExp(r'^\d+$').hasMatch(query)) {
        // Dokładne wyszukiwanie po ID.
        final uri = Uri.parse(
          '$_baseUrl/api/users/$query',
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

        if (response.statusCode == 200) {
          results = [
            Map<String, dynamic>.from(
              jsonDecode(response.body) as Map,
            ),
          ];
        } else if (response.statusCode == 404) {
          results = [];
        } else {
          throw Exception(
            'Błąd wyszukiwania: HTTP ${response.statusCode}',
          );
        }
      } else {
        // Wyszukiwanie po nazwie użytkownika.
        if (query.length < 2) {
          if (!mounted || version != _searchVersion) return;

          setState(() {
            _users = [];
            _loading = false;
            _error = 'Wpisz co najmniej 2 znaki.';
          });
          return;
        }

        final uri = Uri.parse(
          '$_baseUrl/api/users/search',
        ).replace(
          queryParameters: {
            'query': query,
            'page': '0',
            'size': '20',
          },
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

        if (response.statusCode != 200) {
          throw Exception(
            'Błąd wyszukiwania: HTTP ${response.statusCode}',
          );
        }

        final data =
            jsonDecode(response.body) as Map<String, dynamic>;

        results = (data['content'] as List)
            .map(
              (user) => Map<String, dynamic>.from(user as Map),
            )
            .toList();
      }

      if (!mounted || version != _searchVersion) return;

      setState(() {
        _users = results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || version != _searchVersion) return;

      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
        _users = [];
      });
    }
  }

  Future<void> _sendFriendRequest(
    Map<String, dynamic> user,
  ) async {
    final userId = user['id'];

    try {
      final response = await AuthService.authorizedRequest(
        request: (token) => http.post(
          Uri.parse('$_baseUrl/api/friends/request'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'addresseeId': userId,
          }),
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 201) {
        if (!mounted) return;

        setState(() {
          user['friendshipStatus'] = 'PENDING_SENT';
        });

        NotificationService.sukces(
          'Wysłano zaproszenie do ${user['username']}.',
        );
      } else if (response.statusCode == 409) {
        throw Exception(
          'Zaproszenie lub znajomość już istnieje.',
        );
      } else {
        throw Exception(
          'Nie udało się wysłać zaproszenia. '
          'HTTP ${response.statusCode}',
        );
      }
    } catch (e) {
      if (!mounted) return;

      final tekst = e.toString().replaceFirst(
        'Exception: ',
        '',
      );

      NotificationService.blad(tekst);
    }
  }

  void _openUserProfile(Map<String, dynamic> user) {
    final userId = (user['id'] as num).toInt();
    final status = user['friendshipStatus'] as String? ?? 'NONE';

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

  Widget _buildAction(Map<String, dynamic> user) {
    final status = user['friendshipStatus'] as String? ?? 'NONE';

    switch (status) {
      case 'SELF':
        return const Text('To Ty');

      case 'ACCEPTED':
        return const Chip(
          label: Text('Znajomi'),
          avatar: Icon(Icons.people, size: 18),
        );

      case 'PENDING_SENT':
        return const Chip(
          label: Text('Wysłano'),
          avatar: Icon(Icons.schedule, size: 18),
        );

      case 'PENDING_RECEIVED':
        return const Chip(
          label: Text('Oczekujące zaproszenie'),
        );

      default:
        return FilledButton.tonalIcon(
          onPressed: () => _sendFriendRequest(user),
          icon: const Icon(Icons.person_add),
          label: const Text('Dodaj'),
        );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Znajdź graczy'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Nazwa użytkownika lub ID',
                hintText: 'Np. Apatsu albo 2',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Wyczyść',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged('');
                  },
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          if (_loading)
            const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          Expanded(
            child: _users.isEmpty
                ? Center(
                    child: Text(
                      _loading
                          ? 'Wyszukiwanie...'
                          : 'Wpisz nazwę gracza lub jego ID.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.separated(
                    itemCount: _users.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final user = _users[index];
                      final username =
                          user['username'] as String? ?? 'Gracz';

                      return ListTile(
                        onTap: () => _openUserProfile(user),
                        leading: CircleAvatar(
                          child: Text(
                            username.isNotEmpty
                                ? username[0].toUpperCase()
                                : '?',
                          ),
                        ),
                        title: Text(username),
                        subtitle: Text('ID: ${user['id']}'),
                        trailing: _buildAction(user),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
