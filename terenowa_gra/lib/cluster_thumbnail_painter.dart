part of 'main.dart';
class MiniaturaSkupiskaPainter extends CustomPainter {
  final List<Map<String, dynamic>> komorki;
  final Color kolor;

  MiniaturaSkupiskaPainter({
    required this.komorki,
    required this.kolor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (komorki.isEmpty) return;

    final List<List<Offset>> wielokaty = [];
    final List<Offset> wszystkiePunkty = [];

    for (final komorka in komorki) {
      final vertices = komorka['vertices'] as List;

      final punkty = vertices.map((punkt) {
        final wsp = punkt as List;

        final lng = (wsp[1] as num).toDouble();
        final lat = (wsp[0] as num).toDouble();

        return Offset(lng, -lat);
      }).toList();

      wielokaty.add(punkty);
      wszystkiePunkty.addAll(punkty);
    }

    if (wszystkiePunkty.isEmpty) return;

    final minX = wszystkiePunkty
        .map((p) => p.dx)
        .reduce((a, b) => a < b ? a : b);

    final maxX = wszystkiePunkty
        .map((p) => p.dx)
        .reduce((a, b) => a > b ? a : b);

    final minY = wszystkiePunkty
        .map((p) => p.dy)
        .reduce((a, b) => a < b ? a : b);

    final maxY = wszystkiePunkty
        .map((p) => p.dy)
        .reduce((a, b) => a > b ? a : b);

    final szerokosc = maxX - minX;
    final wysokosc = maxY - minY;

    if (szerokosc == 0 || wysokosc == 0) return;

    const margines = 8.0;

    final dostepnaSzerokosc = size.width - margines * 2;
    final dostepnaWysokosc = size.height - margines * 2;

    final skala = [
      dostepnaSzerokosc / szerokosc,
      dostepnaWysokosc / wysokosc,
    ].reduce((a, b) => a < b ? a : b);

    final przesuniecieX =
        (size.width - szerokosc * skala) / 2;

    final przesuniecieY =
        (size.height - wysokosc * skala) / 2;

    final wypelnienie = Paint()
      ..color = kolor.withOpacity(0.55)
      ..style = PaintingStyle.fill;

    final obrys = Paint()
      ..color = kolor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final wielokat in wielokaty) {
      final path = ui.Path();

      for (int i = 0; i < wielokat.length; i++) {
        final punkt = wielokat[i];

        final x = przesuniecieX +
            (punkt.dx - minX) * skala;

        final y = przesuniecieY +
            (punkt.dy - minY) * skala;

        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      path.close();

      canvas.drawPath(path, wypelnienie);
      canvas.drawPath(path, obrys);
    }
  }

  @override
  bool shouldRepaint(
    covariant MiniaturaSkupiskaPainter oldDelegate,
  ) {
    return oldDelegate.komorki != komorki ||
        oldDelegate.kolor != kolor;
  }
}