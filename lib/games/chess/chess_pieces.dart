import 'package:flutter/material.dart';

/// Shaxmat donalari — vektor rasmlar (shriftga bog'liq emas).
/// Qalin konturli, yumshoq soyali "multfilm" uslubi; shoh va farzinda qahrabo tosh.
/// [piece]: 'K Q R B N P' (oq) yoki 'k q r b n p' (qora).
class ChessPiece extends StatelessWidget {
  final String piece;
  final double size;

  /// Qorong'i fon ustida (urilgan donalar, oynalar) — atrofida oq hoshiya.
  final bool onDark;

  const ChessPiece({super.key, required this.piece, required this.size, this.onDark = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: ChessPiecePainter(piece, onDark: onDark)),
      );
}

/// Donaning bitta bo'lagi. Bo'laklar orqadan oldinga qarab chiziladi.
class _Part {
  final Path path;
  final _Kind kind;
  const _Part(this.path, [this.kind = _Kind.body]);
}

enum _Kind { body, gem, line, dot }

class ChessPiecePainter extends CustomPainter {
  final String piece;
  final bool onDark;
  ChessPiecePainter(this.piece, {this.onDark = false});

  bool get _white => piece == piece.toUpperCase();

  static const _ink = Color(0xFF1B1B22);
  static const _whiteFill = [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFFE1E4EC), Color(0xFFCBD0DC)];
  static const _blackFill = [Color(0xFF74747F), Color(0xFF4F4F5A), Color(0xFF41414B), Color(0xFF2E2E36)];

  // Donalar o'zgarmas — bo'laklar bir marta tuziladi
  static final _cache = <String, List<_Part>>{};

  static List<_Part> _partsOf(String type) => _cache.putIfAbsent(
      type,
      () => switch (type) {
            'p' => _pawn(),
            'r' => _rook(),
            'n' => _knight(),
            'b' => _bishop(),
            'q' => _queen(),
            _ => _king(),
          });

  @override
  void paint(Canvas canvas, Size size) {
    final parts = _partsOf(piece.toLowerCase());
    canvas.save();
    canvas.scale(size.width / 100);

    // Yerdagi soya
    canvas.drawOval(const Rect.fromLTWH(20, 87, 64, 10),
        Paint()..color = Colors.black.withValues(alpha: 0.22));

    if (onDark) {
      final halo = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFDDE3EA);
      for (final p in parts) {
        if (p.kind == _Kind.body) canvas.drawPath(p.path, halo);
      }
    }

    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _ink;
    final detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _white ? _ink : const Color(0xFF17171C);

    for (final p in parts) {
      switch (p.kind) {
        case _Kind.body:
          canvas.drawPath(
            p.path,
            Paint()
              ..shader = LinearGradient(
                colors: _white ? _whiteFill : _blackFill,
                stops: const [0, 0.5, 0.74, 1],
              ).createShader(p.path.getBounds()),
          );
          canvas.drawPath(p.path, outline);
        case _Kind.gem:
          canvas.drawPath(p.path, Paint()..color = const Color(0xFFFFA928));
          canvas.drawPath(p.path, detail);
        case _Kind.line:
          canvas.drawPath(p.path, detail);
        case _Kind.dot:
          canvas.drawPath(p.path, Paint()..color = _white ? _ink : const Color(0xFFDDE3EA));
      }
    }
    canvas.restore();
  }

  // ---- shakllar (100 x 100 maydonda)

  static Path _rr(double l, double t, double r, double b, double radius) =>
      Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(radius)));

  static Path _ball(double x, double y, double radius) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));

  // <shapes>
  static List<_Part> _pawn() => [
        _Part(Path()
          ..moveTo(40, 48)
          ..cubicTo(40, 62, 33, 70, 28, 80)
          ..lineTo(72, 80)
          ..cubicTo(67, 70, 60, 62, 60, 48)
          ..close()),
        _Part(_rr(22, 78, 78, 91, 6)),
        _Part(_ball(50, 31, 15)),
        _Part(_rr(33, 45, 67, 54, 4.5)),
      ];

  static List<_Part> _rook() => [
        _Part(Path()
          ..moveTo(35, 38)
          ..cubicTo(35, 56, 31, 66, 27, 78)
          ..lineTo(73, 78)
          ..cubicTo(69, 66, 65, 56, 65, 38)
          ..close()),
        _Part(_rr(18, 77, 82, 91, 6)),
        _Part(Path()
          ..moveTo(25, 14)
          ..lineTo(38, 14)
          ..lineTo(38, 22)
          ..lineTo(44, 22)
          ..lineTo(44, 14)
          ..lineTo(56, 14)
          ..lineTo(56, 22)
          ..lineTo(62, 22)
          ..lineTo(62, 14)
          ..lineTo(75, 14)
          ..lineTo(73, 35)
          ..cubicTo(72, 39, 70, 41, 66, 41)
          ..lineTo(34, 41)
          ..cubicTo(30, 41, 28, 39, 27, 35)
          ..close()),
      ];

  static List<_Part> _knight() => [
        _Part(Path()
          ..moveTo(31, 79)
          ..cubicTo(30, 66, 46, 60, 47, 48)
          ..cubicTo(41, 52, 35, 52, 31, 56)
          ..cubicTo(26, 61, 17, 57, 17, 50)
          ..cubicTo(17, 43, 26, 38, 29, 28)
          ..cubicTo(31, 21, 36, 17, 42, 15)
          ..lineTo(44, 6)
          ..lineTo(53, 14)
          ..cubicTo(74, 18, 83, 40, 76, 79)
          ..close()),
        _Part(
            Path()
              ..moveTo(57, 24)
              ..cubicTo(69, 32, 71, 50, 67, 68),
            _Kind.line),
        _Part(_ball(39, 30, 3.2), _Kind.dot),
        _Part(_ball(24, 49, 2), _Kind.dot),
        _Part(_rr(21, 78, 83, 91, 6)),
      ];

  static List<_Part> _bishop() => [
        _Part(Path()
          ..moveTo(41, 54)
          ..cubicTo(40, 66, 34, 70, 29, 80)
          ..lineTo(71, 80)
          ..cubicTo(66, 70, 60, 66, 59, 54)
          ..close()),
        _Part(_rr(20, 78, 80, 91, 6)),
        _Part(_ball(50, 11, 5.5)),
        _Part(Path()
          ..moveTo(50, 15)
          ..cubicTo(62, 23, 70, 34, 68, 43)
          ..cubicTo(67, 50, 59, 53, 50, 53)
          ..cubicTo(41, 53, 33, 50, 32, 43)
          ..cubicTo(30, 34, 38, 23, 50, 15)
          ..close()),
        _Part(
            Path()
              ..moveTo(62, 25)
              ..lineTo(50, 38),
            _Kind.line),
        _Part(_rr(32, 51, 68, 60, 4.5)),
      ];

  static List<_Part> _queen() => [
        _Part(Path()
          ..moveTo(27, 70)
          ..lineTo(14, 32)
          ..lineTo(33, 48)
          ..lineTo(32, 20)
          ..lineTo(45, 43)
          ..lineTo(50, 15)
          ..lineTo(55, 43)
          ..lineTo(68, 20)
          ..lineTo(67, 48)
          ..lineTo(86, 32)
          ..lineTo(73, 70)
          ..close()),
        _Part(_ball(14, 29, 5)),
        _Part(_ball(32, 17, 5)),
        _Part(_ball(50, 12, 5.5)),
        _Part(_ball(68, 17, 5)),
        _Part(_ball(86, 29, 5)),
        _Part(_ball(50, 58, 5), _Kind.gem),
        _Part(_rr(25, 68, 75, 79, 5)),
        _Part(_rr(18, 78, 82, 91, 6)),
      ];

  static List<_Part> _king() => [
        _Part(Path()
          ..moveTo(46, 4)
          ..lineTo(54, 4)
          ..lineTo(54, 11)
          ..lineTo(61, 11)
          ..lineTo(61, 19)
          ..lineTo(54, 19)
          ..lineTo(54, 34)
          ..lineTo(46, 34)
          ..lineTo(46, 19)
          ..lineTo(39, 19)
          ..lineTo(39, 11)
          ..lineTo(46, 11)
          ..close()),
        _Part(Path()
          ..moveTo(50, 36)
          ..cubicTo(43, 24, 24, 22, 16, 32)
          ..cubicTo(8, 43, 21, 56, 28, 70)
          ..lineTo(72, 70)
          ..cubicTo(79, 56, 92, 43, 84, 32)
          ..cubicTo(76, 22, 57, 24, 50, 36)
          ..close()),
        _Part(
            Path()
              ..moveTo(50, 36)
              ..lineTo(50, 48),
            _Kind.line),
        _Part(_ball(50, 56, 5), _Kind.gem),
        _Part(_rr(25, 68, 75, 79, 5)),
        _Part(_rr(18, 78, 82, 91, 6)),
      ];
  // </shapes>

  @override
  bool shouldRepaint(covariant ChessPiecePainter old) =>
      old.piece != piece || old.onDark != onDark;
}
