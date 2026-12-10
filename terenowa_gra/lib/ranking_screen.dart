import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'public_profile_screen.dart';
import 'notification_service.dart';

class RankingScreen extends StatefulWidget {
  final bool aktywny;

  const RankingScreen({
    super.key,
    required this.aktywny,
  });

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  static const String _adresBackend =
      'http://10.0.2.2:8081/api/rankings';

  // false = ranking ogólny, true = tygodniowy
  bool _rankingTygodniowy = false;

  // false = wszyscy gracze, true = znajomi
  bool _rankingZnajomych = false;

  bool _ladowanie = true;
  String? _blad;

  List<Map<String, dynamic>> _gracze = [];
  Map<String, dynamic>? _mojaPozycja;

  @override
  void initState() {
    super.initState();
    _pobierzRanking();
  }

  @override
  void didUpdateWidget(covariant RankingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.aktywny && !oldWidget.aktywny) {
      _pobierzRanking();
    }
  }

  // =====================================================
  // POBIERANIE RANKINGU
  // =====================================================

  Future<void> _pobierzRanking() async {
    if (!mounted) return;
    final mialoDane = _gracze.isNotEmpty || _mojaPozycja != null;

    setState(() {
      if (!mialoDane) {
        _ladowanie = true;
      }
      _blad = null;
    });

    try {
      final typ = _rankingTygodniowy ? 'weekly' : 'overall';

      final adresRankingu = _rankingZnajomych
          ? '$_adresBackend/friends/$typ?limit=100'
          : '$_adresBackend/$typ?limit=100';

      final adresMojejPozycji = _rankingZnajomych
          ? '$_adresBackend/friends/me/$typ'
          : '$_adresBackend/me/$typ';

      // Oba żądania korzystają z automatycznego odświeżania JWT.
      final odpowiedzi = await Future.wait<http.Response>([
        AuthService.authorizedRequest(
          request: (token) => http.get(
            Uri.parse(adresRankingu),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          ).timeout(const Duration(seconds: 15)),
        ),
        AuthService.authorizedRequest(
          request: (token) => http.get(
            Uri.parse(adresMojejPozycji),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
            },
          ).timeout(const Duration(seconds: 15)),
        ),
      ]);

      final odpowiedzRankingu = odpowiedzi[0];
      final odpowiedzMojejPozycji = odpowiedzi[1];

      if (odpowiedzRankingu.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać rankingu: '
          'HTTP ${odpowiedzRankingu.statusCode}.',
        );
      }

      if (odpowiedzMojejPozycji.statusCode != 200) {
        throw Exception(
          'Nie udało się pobrać Twojej pozycji: '
          'HTTP ${odpowiedzMojejPozycji.statusCode}.',
        );
      }

      final dynamic daneRankingu =
          jsonDecode(odpowiedzRankingu.body);

      if (daneRankingu is! List) {
        throw Exception('Serwer zwrócił nieprawidłowy ranking.');
      }

      final gracze = daneRankingu
          .map(
            (element) => Map<String, dynamic>.from(element as Map),
          )
          .toList();

      final dynamic daneMojejPozycji =
          jsonDecode(odpowiedzMojejPozycji.body);

      final Map<String, dynamic>? mojaPozycja =
          daneMojejPozycji is Map
              ? Map<String, dynamic>.from(daneMojejPozycji)
              : null;

      if (!mounted) return;

      setState(() {
        _gracze = gracze;
        _mojaPozycja = mojaPozycja;
        _ladowanie = false;
      });
    } catch (blad) {
      if (!mounted) return;

      setState(() {
        _blad = mialoDane
            ? null
            : blad.toString().replaceFirst('Exception: ', '');
        _ladowanie = false;
      });

      if (mialoDane) {
        NotificationService.blad(
          'Nie udało się odświeżyć rankingu.',
        );
      }
    }
  }

  // =====================================================
  // ZMIANA TYPU RANKINGU
  // =====================================================

  void _zmienRanking(bool tygodniowy) {
    if (_rankingTygodniowy == tygodniowy) return;

    setState(() {
      _rankingTygodniowy = tygodniowy;
    });

    _pobierzRanking();
  }

  // =====================================================
  // ZMIANA ZAKRESU RANKINGU
  // =====================================================

  void _zmienZakresRankingu(bool znajomi) {
    if (_rankingZnajomych == znajomi) return;

    setState(() {
      _rankingZnajomych = znajomi;
    });

    _pobierzRanking();
  }

  // =====================================================
  // OTWORZENIE PROFILU OSOBY Z RANKINGU
  // =====================================================

  Future<void> _otworzProfil(Map<String, dynamic> gracz) async {
    final userId = (gracz['userId'] as num).toInt();

    // W rankingu znajomych wiemy już, że gracz jest znajomym.
    if (_rankingZnajomych) {
      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            userId: userId,
            isFriend: true,
          ),
        ),
      );
      return;
    }

    // W rankingu ogólnym pobieramy status znajomości.
    try {
      final response = await AuthService.authorizedRequest(
        request: (token) => http.get(
          Uri.parse('http://10.0.2.2:8081/api/users/$userId'),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Nie udało się sprawdzić profilu gracza.',
        );
      }

      final dane = jsonDecode(response.body) as Map<String, dynamic>;
      final status = dane['friendshipStatus']?.toString() ?? 'NONE';

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            userId: userId,
            isFriend: status == 'ACCEPTED',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      final tekst = e.toString().replaceFirst(
        'Exception: ',
        '',
      );

      NotificationService.blad(tekst);
    }
  }

  // =====================================================
  // GŁÓWNY WIDOK
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final tytul = _rankingZnajomych
        ? (_rankingTygodniowy
            ? 'Najlepsi znajomi w tym tygodniu'
            : 'Ranking ogólny wśród znajomych')
        : (_rankingTygodniowy
            ? 'Najlepsi gracze w tym tygodniu'
            : 'Najlepsi gracze wszech czasów');

    return Column(
      children: [
        // Wybór zakresu: wszyscy lub znajomi.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: false,
                label: Text('Wszyscy'),
                icon: Icon(Icons.public),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text('Znajomi'),
                icon: Icon(Icons.people_alt_outlined),
              ),
            ],
            selected: {_rankingZnajomych},
            onSelectionChanged: (wybor) {
              _zmienZakresRankingu(wybor.first);
            },
          ),
        ),

        // Wybór okresu: ogólny lub tygodniowy.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: false,
                label: Text('Ogólny'),
                icon: Icon(Icons.emoji_events_outlined),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text('Tygodniowy'),
                icon: Icon(Icons.date_range),
              ),
            ],
            selected: {_rankingTygodniowy},
            onSelectionChanged: (wybor) {
              _zmienRanking(wybor.first);
            },
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            tytul,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
            textAlign: TextAlign.center,
          ),
        ),

        Expanded(
          child: _zawartoscRankingu(),
        ),
      ],
    );
  }

  Widget _avatarGracza(String? avatarUrl, {double rozmiar = 24}) {
    final url = avatarUrl?.trim();

    return CircleAvatar(
      radius: rozmiar,
      backgroundColor: Colors.green.withValues(alpha: 0.12),
      foregroundImage: url != null && url.isNotEmpty
          ? NetworkImage(
              url.startsWith('http')
                  ? url
                  : 'http://10.0.2.2:8081$url',
            )
          : null,
      child: Icon(
        Icons.person,
        size: rozmiar,
        color: Colors.green,
      ),
    );
  }

  Widget _numerPozycji(int pozycja) {
    final Map<int, Color> kolory = {
      1: const Color(0xFFFFB800), // złoto
      2: const Color(0xFF9E9E9E), // srebro
      3: const Color(0xFFCD7F32), // brąz
    };

    final kolor = kolory[pozycja];

    if (kolor == null) {
      return SizedBox(
        width: 34,
        child: Text(
          '$pozycja.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.grey,
          ),
        ),
      );
    }

    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: kolor,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: kolor.withValues(alpha: 0.4),
            blurRadius: 7,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: kolor.withValues(alpha: 0.9),
          width: 1.5,
        ),
      ),
      child: Text(
        '$pozycja',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }


  // =====================================================
  // ZAWARTOŚĆ RANKINGU
  // =====================================================


  Widget _zawartoscRankingu() {
    if (_ladowanie) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_blad != null) {
      return Center(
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
                _blad!,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pobierzRanking,
                icon: const Icon(Icons.refresh),
                label: const Text('Spróbuj ponownie'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _pobierzRanking,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),

        // Karta własnej pozycji i lista graczy.
        itemCount: _gracze.length + 1,

        itemBuilder: (context, index) {
          if (index == 0) {
            return _kartaMojejPozycji();
          }

          final gracz = _gracze[index - 1];

          final pozycja =
              (gracz['position'] as num?)?.toInt() ?? index;

          final nazwa =
              gracz['username']?.toString() ?? 'Gracz';

          final punkty =
              (gracz['points'] as num?)?.toInt() ?? 0;

          final mojaId = _mojaPozycja?['userId']?.toString();
          final graczId = gracz['userId']?.toString();

          final czyJa =
              mojaId != null && mojaId == graczId;

          return Card(
            margin: const EdgeInsets.symmetric(vertical: 5),
            color: czyJa
                ? Theme.of(context).colorScheme.primaryContainer
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: czyJa
                  ? BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : BorderSide.none,
            ),
            child: ListTile(
              onTap: czyJa
                  ? null
                  : () => _otworzProfil(gracz),

              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _numerPozycji(pozycja),
                  const SizedBox(width: 8),
                  _avatarGracza(
                    gracz['avatarUrl']?.toString(),
                    rozmiar: 21,
                  ),
                ],
              ),
              title: Text(
                czyJa ? '$nazwa (Ty)' : nazwa,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: czyJa
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
              ),
              //subtitle: Text('Miejsce $pozycja'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$punkty',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text('punktów'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // =====================================================
  // KARTA WŁASNEJ POZYCJI
  // =====================================================

  Widget _kartaMojejPozycji() {
    final moja = _mojaPozycja;

    if (moja == null) {
      return const Card(
        margin: EdgeInsets.only(top: 4, bottom: 16),
        child: ListTile(
          leading: Icon(Icons.person_outline),
          title: Text('Twoja pozycja'),
          subtitle: Text(
            'Nie udało się ustalić pozycji.',
          ),
        ),
      );
    }

    final pozycja =
        (moja['position'] as num?)?.toInt() ?? 0;

    final punkty =
        (moja['points'] as num?)?.toInt() ?? 0;

    final nazwa =
        moja['username']?.toString() ?? 'Gracz';

    return Card(
      margin: const EdgeInsets.only(top: 4, bottom: 16),
      color: Theme.of(context).colorScheme.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 2,
        ),
      ),
      child: ListTile(
        leading: _avatarGracza(
          moja['avatarUrl']?.toString(),
          rozmiar: 25,
        ),
        title: const Text(
          'Twoja pozycja',
          style: TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text('$nazwa • Miejsce $pozycja'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '$punkty',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text('punktów'),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // IKONY POZYCJI
  // =====================================================

  Widget _ikonaPozycji(int pozycja) {
    if (pozycja == 1) {
      return const CircleAvatar(
        backgroundColor: Color(0xFFFFD54F),
        child: Icon(
          Icons.emoji_events,
          color: Colors.brown,
        ),
      );
    }

    if (pozycja == 2) {
      return const CircleAvatar(
        backgroundColor: Color(0xFFCFD8DC),
        child: Icon(
          Icons.emoji_events,
          color: Colors.blueGrey,
        ),
      );
    }

    if (pozycja == 3) {
      return const CircleAvatar(
        backgroundColor: Color(0xFFBCAAA4),
        child: Icon(
          Icons.emoji_events,
          color: Colors.brown,
        ),
      );
    }

    return CircleAvatar(
      backgroundColor: Colors.green.withValues(alpha: 0.12),
      child: Text(
        '$pozycja',
        style: const TextStyle(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
