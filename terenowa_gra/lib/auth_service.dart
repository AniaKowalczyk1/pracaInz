import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';


class ApiException implements Exception {
  final int statusCode;
  final Map<String, dynamic> data;
  final String message;

  ApiException({
    required this.statusCode,
    required this.data,
    required this.message,
  });

  @override
  String toString() => message;
}


class AuthService {
    static const String _baseUrl = 'http://10.0.2.2:8081/api/auth';

    static const FlutterSecureStorage _storage =
        FlutterSecureStorage();

    static Future<String?> getAccessToken() async {
        return _storage.read(key: 'accessToken');
    }

    static Future<String?> getRefreshToken() async {
        return _storage.read(key: 'refreshToken');
    }

    static Future<int?> getCurrentUserId() async {
        final token = await getAccessToken();

        if (token == null || token.isEmpty) {
            return null;
        }

        try {
            final czesci = token.split('.');

            if (czesci.length != 3) {
            return null;
            }

            final payload = utf8.decode(
            base64Url.decode(
                base64Url.normalize(czesci[1]),
            ),
            );

            final dane = jsonDecode(payload) as Map<String, dynamic>;

            return int.tryParse(dane['sub']?.toString() ?? '');
        } catch (blad) {
            debugPrint('Nie udało się odczytać ID użytkownika z JWT: $blad');
            return null;
        }
    }

    static Future<void> saveTokens(
        Map<String, dynamic> data,
    ) async {
        final accessToken = data['accessToken'] as String?;
        final refreshToken = data['refreshToken'] as String?;

        if (accessToken == null || refreshToken == null) {
        throw Exception('Serwer nie zwrócił wymaganych tokenów.');
        }

        await _storage.write(
        key: 'accessToken',
        value: accessToken,
        );

        await _storage.write(
        key: 'refreshToken',
        value: refreshToken,
        );
    }

    static Future<void> clearTokens() async {
        await _storage.delete(key: 'accessToken');
        await _storage.delete(key: 'refreshToken');
    }

    
    static Future<Map<String, dynamic>> login({
        required String login,
        required String password,
        }) async {
        final response = await http
            .post(
                Uri.parse('$_baseUrl/login'),
                headers: {
                'Content-Type': 'application/json',
                },
                body: jsonEncode({
                'login': login,
                'password': password,
                }),
            )
            .timeout(const Duration(seconds: 15));

        // Przy błędzie 403 metoda rzuci ApiException.
        // Tokeny zapisujemy wyłącznie po udanym logowaniu.
        final data = _decodeResponse(response);

        await saveTokens(data);

        return data;
    }



    static Future<void> logout() async {
    final refreshToken = await getRefreshToken();

    try {
        if (refreshToken != null && refreshToken.isNotEmpty) {
        final response = await http
            .post(
                Uri.parse('$_baseUrl/logout'),
                headers: {
                'Content-Type': 'application/json',
                },
                body: jsonEncode({
                'refreshToken': refreshToken,
                }),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode < 200 ||
            response.statusCode >= 300) {
            throw Exception(
            'Serwer nie potwierdził wylogowania '
            '(HTTP ${response.statusCode})',
            );
        }
        }
    } finally {
        // Usuń tokeny z urządzenia również wtedy,
        // gdy serwer jest niedostępny.
        await clearTokens();
    }
    }

    static String opisSilyHasla(int wynik) {
        if (wynik == 0) return 'Nie wpisano hasła';
        if (wynik <= 2) return 'Słabe hasło';
        if (wynik == 3) return 'Średnie hasło';
        if (wynik == 4) return 'Silne hasło';

        return 'Bardzo silne hasło';
    }

    static Color kolorSilyHasla(int wynik) {
        if (wynik <= 2) return Colors.red;
        if (wynik == 3) return Colors.orange;
        if (wynik == 4) return Colors.lightGreen;
        return Colors.green;
    }

    static int ocenSileHasla(String haslo) {
        int wynik = 0;

        if (haslo.length >= 8) wynik++;
        if (RegExp(r'[A-Z]').hasMatch(haslo)) wynik++;
        if (RegExp(r'[a-z]').hasMatch(haslo)) wynik++;
        if (RegExp(r'[0-9]').hasMatch(haslo)) wynik++;
        if (RegExp(r'[^A-Za-z0-9]').hasMatch(haslo)) wynik++;

        return wynik;
    }



    static Future<Map<String, dynamic>> register({
        required String username,
        required String email,
        required String password,
    }) async {
        // Sprawdzenie siły hasła
        final silaHasla = ocenSileHasla(password);

        if (silaHasla < 4) {
            throw Exception(
                'Hasło jest za słabe. Musi spełniać przynajmniej 4 z 5 wymagań.'
            );
        }

        final response = await http
            .post(
            Uri.parse('$_baseUrl/register'),
            headers: {
                'Content-Type': 'application/json',
            },
            body: jsonEncode({
                'username': username,
                'email': email,
                'password': password,
            }),
            )
            .timeout(const Duration(seconds: 15));
        
        //   print('REGISTER HTTP: ${response.statusCode}');
        //   print('REGISTER BODY: ${response.body}');

        return _decodeResponse(response);
    }

    static Future<Map<String, dynamic>> verifyEmail({
        required String email,
        required String code,
    }) async {
        final response = await http.post(
            Uri.parse('$_baseUrl/verify-email'),
            headers: {
                'Content-Type': 'application/json',
            },
            body: jsonEncode({
                'email': email.trim(),
                'code': code.trim(),
            }),
        ).timeout(const Duration(seconds: 15));

        return _decodeResponse(response);
    }

    static Future<Map<String, dynamic>> resendVerificationCode({
        required String email,
    }) async {
        final response = await http.post(
            Uri.parse('$_baseUrl/resend-verification'),
            headers: {
                'Content-Type': 'application/json',
            },
            body: jsonEncode({
                'email': email.trim(),
            }),
        ).timeout(const Duration(seconds: 15));

        return _decodeResponse(response);
    }

    static Future<Map<String, dynamic>> forgotPassword({
        required String email,
        }) async {
        final response = await http.post(
            Uri.parse('$_baseUrl/forgot-password'),
            headers: {
            'Content-Type': 'application/json',
            },
            body: jsonEncode({
            'email': email.trim(),
            }),
        ).timeout(const Duration(seconds: 15));

        return _decodeResponse(response);
        }

        static Future<Map<String, dynamic>> resetPassword({
        required String email,
        required String code,
        required String newPassword,
        }) async {
        final response = await http.post(
            Uri.parse('$_baseUrl/reset-password'),
            headers: {
            'Content-Type': 'application/json',
            },
            body: jsonEncode({
            'email': email.trim(),
            'code': code.trim(),
            'newPassword': newPassword,
            }),
        ).timeout(const Duration(seconds: 15));

        return _decodeResponse(response);
    }

    
    static Map<String, dynamic> _decodeResponse(
        http.Response response,
        ) {
        Map<String, dynamic> data = {};

        try {
            final decoded = jsonDecode(response.body);

            if (decoded is Map<String, dynamic>) {
            data = decoded;
            }
        } catch (_) {
            // Odpowiedź serwera nie zawiera JSON.
        }

        if (response.statusCode < 200 ||
            response.statusCode >= 300) {
            final message = data['message'] ??
                data['error'] ??
                'Serwer zwrócił błąd HTTP ${response.statusCode}.';

            throw ApiException(
            statusCode: response.statusCode,
            data: data,
            message: message.toString(),
            );
        }

        return data;
    }


    static Future<bool> przywrocSesje() async {
        return refreshAccessToken();
    }

    
    static Future<bool>? _refreshInProgress;

    static Future<bool> refreshAccessToken({
    String? rejectedAccessToken,
    }) async {
    // Jeśli inne żądanie już odświeża token, czekamy na jego wynik.
    final ongoingRefresh = _refreshInProgress;

    if (ongoingRefresh != null) {
        return ongoingRefresh;
    }

    // Sprawdzamy, czy token nie został już zmieniony przez inne żądanie.
    if (rejectedAccessToken != null) {
        final currentToken = await getAccessToken();

        if (currentToken != null &&
            currentToken.isNotEmpty &&
            currentToken != rejectedAccessToken) {
        return true;
        }
    }

    // Ponowna kontrola po await — zabezpieczenie przed wyścigiem.
    final refreshAfterRead = _refreshInProgress;

    if (refreshAfterRead != null) {
        return refreshAfterRead;
    }

    final future = _doRefresh();
    _refreshInProgress = future;

    try {
        return await future;
    } finally {
        if (identical(_refreshInProgress, future)) {
        _refreshInProgress = null;
        }
    }
    }

    static Future<bool> _doRefresh() async {
    try {
        final refreshToken = await getRefreshToken();

        if (refreshToken == null || refreshToken.isEmpty) {
        print('REFRESH: brak refresh tokenu');
        await clearTokens();
        return false;
        }

        print('REFRESH: wysyłam żądanie do backendu');

        final response = await http.post(
        Uri.parse('$_baseUrl/refresh'),
        headers: {
            'Content-Type': 'application/json',
        },
        body: jsonEncode({
            'refreshToken': refreshToken,
        }),
        ).timeout(const Duration(seconds: 15));

        // Nie wypisujemy response.body, bo zawiera tokeny.
        print('REFRESH: HTTP ${response.statusCode}');

        if (response.statusCode == 200) {
        final data = _decodeResponse(response);

        await saveTokens(data);

        print('REFRESH: zapisano nowe tokeny');
        return true;
        }

        if (response.statusCode == 401 ||
            response.statusCode == 403) {
        print('REFRESH: refresh token został odrzucony');
        await clearTokens();
        return false;
        }

        print('REFRESH: błąd serwera HTTP ${response.statusCode}');
        return false;

    } catch (e) {
        // Przy błędzie sieciowym nie usuwamy zapisanych tokenów.
        print('REFRESH: wyjątek $e');
        return false;
    }
    }

    
    
    static Future<http.Response> authorizedRequest({
        required Future<http.Response> Function(String token) request,
    }) async {
    String? token = await getAccessToken();

    // Jeśli nie ma access tokenu, próbujemy odtworzyć sesję.
    if (token == null || token.isEmpty) {
        final refreshed = await refreshAccessToken();

        if (!refreshed) {
        throw Exception('Sesja wygasła. Zaloguj się ponownie.');
        }

        token = await getAccessToken();
    }

    if (token == null || token.isEmpty) {
        throw Exception('Brak access token.');
    }

    // Zapamiętujemy token użyty w pierwszym żądaniu.
    final rejectedToken = token;

    // Pierwsze żądanie.
    http.Response response = await request(token);

    print('AUTH: pierwsza odpowiedź HTTP ${response.statusCode}');

    // Odświeżamy wyłącznie przy 401.
    if (response.statusCode == 401) {
        print('AUTH: otrzymano 401, sprawdzam token');

        final refreshed = await refreshAccessToken(
        rejectedAccessToken: rejectedToken,
        );

        if (!refreshed) {
        print('AUTH: odświeżenie nie powiodło się');
        return response;
        }

        final newToken = await getAccessToken();

        if (newToken == null || newToken.isEmpty) {
        throw Exception('Nie udało się pobrać nowego tokenu.');
        }

        print('AUTH: ponawiam zapytanie z nowym tokenem');

        // Ponawiamy żądanie tylko jeden raz.
        response = await request(newToken);

        print(
        'AUTH: odpowiedź po ponowieniu HTTP ${response.statusCode}',
        );
    }

    return response;
    }


}