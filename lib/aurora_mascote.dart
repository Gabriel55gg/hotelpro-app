import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'main.dart';

/// Humor do mascote: muda o rostinho e os movimentos.
enum AuroraHumor { parada, pensando, feliz }

/// Mascote animado da Aurora, desenhado por código (não usa imagens).
///
///  • parada:   flutua, pisca de tempos em tempos e sorri.
///  • pensando: olha para cima, faz "o" com a boca e estrelinhas giram em volta.
///  • feliz:    olhos sorridentes, boca aberta e acena com a mãozinha.
///
/// Uso:  AuroraMascote(tamanho: 120, humor: AuroraHumor.feliz)
class AuroraMascote extends StatefulWidget {
  final double tamanho;
  final AuroraHumor humor;

  /// false = fica parado (útil em listas, para não gastar bateria).
  final bool animar;
  const AuroraMascote({super.key, this.tamanho = 120, this.humor = AuroraHumor.parada, this.animar = true});

  @override
  State<AuroraMascote> createState() => _AuroraMascoteState();
}

class _AuroraMascoteState extends State<AuroraMascote> with SingleTickerProviderStateMixin {
  // Um ciclo completo dura 6 segundos; tudo (flutuar, piscar, brilhar) sai dele.
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respeita "reduzir animações" do celular.
    if (!widget.animar || MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: 'Mascote da assistente',
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.tamanho,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: _AuroraPainter(_c.value, widget.humor, c)),
          ),
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final double t; // 0..1 (um ciclo de 6 s)
  final AuroraHumor humor;
  final HotelColors c;
  _AuroraPainter(this.t, this.humor, this.c);

  static const _marinho = Color(0xFF16315C);
  static const _rosa = Color(0xFFFF8FA8);
  static const _pessego = Color(0xFFFFD9B8);

  // 1 = olho aberto, 0 = fechado. Pisca duas vezes por ciclo.
  double _abertura(double seg) {
    double piscar(double ini) {
      final d = seg - ini;
      if (d < 0 || d > 0.2) return 1;
      return (d - 0.1).abs() / 0.1;
    }

    return math.min(piscar(2.5), piscar(5.3));
  }

  void _brilho(Canvas canvas, Offset p, double r, Color cor) {
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - r, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = cor);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final seg = t * 6;
    final bob = math.sin(t * 4 * math.pi) * s * 0.025; // flutua (2 vezes por ciclo)
    final cx = s * 0.5;
    final cy = s * 0.58 + bob;
    final pensando = humor == AuroraHumor.pensando;
    final feliz = humor == AuroraHumor.feliz;

    // ---- sombra no chão (diminui quando ele sobe)
    final esc = 1 + (bob / (s * 0.025)) * 0.12;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, s * 0.93), width: s * 0.42 * esc, height: s * 0.06 * esc),
      Paint()..color = Colors.black.withValues(alpha: 0.12),
    );

    // ---- brilho suave atrás
    canvas.drawCircle(
      Offset(cx, cy),
      s * 0.36,
      Paint()
        ..color = c.brand.withValues(alpha: 0.18 + 0.06 * math.sin(t * 4 * math.pi))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.06),
    );

    // ---- antena com estrelinha
    canvas.drawLine(
      Offset(cx, cy - s * 0.29),
      Offset(cx, cy - s * 0.38),
      Paint()
        ..color = c.brand
        ..strokeWidth = s * 0.02
        ..strokeCap = StrokeCap.round,
    );
    final pisca = 0.85 + 0.15 * math.sin(t * 6 * math.pi);
    _brilho(canvas, Offset(cx, cy - s * 0.41), s * 0.06 * pisca, _pessego);

    // ---- corpo
    final corpo = Rect.fromCenter(center: Offset(cx, cy), width: s * 0.66, height: s * 0.62);
    canvas.drawOval(
      corpo,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(c.brand, Colors.white, 0.35)!, c.brand],
        ).createShader(corpo),
    );

    // ---- mãozinhas
    final maoCor = Color.lerp(c.brand, Colors.white, 0.2)!;
    final maoPaint = Paint()..color = maoCor;
    canvas.drawCircle(Offset(cx - s * 0.36, cy + s * 0.06 + bob * 0.5), s * 0.055, maoPaint);
    final aceno = feliz ? -s * 0.16 - math.sin(t * 12 * math.pi).abs() * s * 0.05 : bob * 0.5;
    canvas.drawCircle(Offset(cx + s * 0.36, cy + s * 0.06 + aceno), s * 0.055, maoPaint);

    // ---- placa branca do rosto
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + s * 0.02), width: s * 0.5, height: s * 0.36),
        Radius.circular(s * 0.17),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.96),
    );

    // ---- olhos
    final olhoY = cy - s * 0.01;
    final deslocX = pensando ? s * 0.012 : math.sin(t * 2 * math.pi) * s * 0.006;
    final deslocY = pensando ? -s * 0.014 : 0.0;
    final ab = _abertura(seg);
    final tinta = Paint()..color = _marinho;
    for (final lado in [-1.0, 1.0]) {
      final ex = cx + lado * s * 0.1 + deslocX;
      final ey = olhoY + deslocY;
      if (feliz) {
        // olhos sorridentes  ^ ^
        canvas.drawArc(
          Rect.fromCenter(center: Offset(ex, ey + s * 0.012), width: s * 0.08, height: s * 0.08),
          math.pi,
          math.pi,
          false,
          Paint()
            ..color = _marinho
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.022
            ..strokeCap = StrokeCap.round,
        );
      } else {
        final h = math.max(s * 0.012, s * 0.095 * ab);
        canvas.drawOval(Rect.fromCenter(center: Offset(ex, ey), width: s * 0.065, height: h), tinta);
        if (ab > 0.5) {
          canvas.drawCircle(Offset(ex + s * 0.012, ey - s * 0.02 * ab), s * 0.012, Paint()..color = Colors.white);
        }
      }
    }

    // ---- bochechas
    final bochecha = Paint()..color = _rosa.withValues(alpha: feliz ? 0.7 : 0.45);
    final bocaY = cy + s * 0.085;
    canvas.drawCircle(Offset(cx - s * 0.17, bocaY - s * 0.005), s * 0.035, bochecha);
    canvas.drawCircle(Offset(cx + s * 0.17, bocaY - s * 0.005), s * 0.035, bochecha);

    // ---- boca
    if (pensando) {
      final r = s * 0.018 + s * 0.004 * math.sin(t * 12 * math.pi);
      canvas.drawCircle(Offset(cx + s * 0.01, bocaY + s * 0.01), r, tinta);
    } else if (feliz) {
      final boca = Rect.fromCenter(center: Offset(cx, bocaY - s * 0.005), width: s * 0.13, height: s * 0.1);
      canvas.drawArc(boca, 0, math.pi, true, tinta);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, bocaY + s * 0.022), width: s * 0.07, height: s * 0.05),
        0,
        math.pi,
        true,
        Paint()..color = _rosa,
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(cx, bocaY - s * 0.01), width: s * 0.11, height: s * 0.08),
        0.2,
        math.pi - 0.4,
        false,
        Paint()
          ..color = _marinho
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.02
          ..strokeCap = StrokeCap.round,
      );
    }

    // ---- estrelinhas em volta
    if (pensando) {
      // giram ao redor enquanto ela "pensa"
      for (var k = 0; k < 2; k++) {
        final ang = t * 12 * math.pi + k * math.pi;
        final p = Offset(cx + math.cos(ang) * s * 0.42, cy + math.sin(ang) * s * 0.22 - s * 0.05);
        _brilho(canvas, p, s * 0.04, k == 0 ? _pessego : Colors.white);
      }
    } else {
      final a = 0.8 + 0.2 * math.sin(t * 6 * math.pi);
      final b = 0.8 + 0.2 * math.sin(t * 6 * math.pi + 2);
      _brilho(canvas, Offset(cx - s * 0.4, cy - s * 0.26), s * 0.035 * a, _pessego);
      _brilho(canvas, Offset(cx + s * 0.4, cy - s * 0.2), s * 0.028 * b, Colors.white.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.t != t || old.humor != humor || old.c != c;
}