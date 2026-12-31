part of 'main.dart';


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
