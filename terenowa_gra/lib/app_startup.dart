part of 'main.dart';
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