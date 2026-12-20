import 'dart:math';

import 'package:flutter/material.dart';

import '../../ui/sfx.dart';
import 'chess_game.dart';
import 'chess_judge.dart';
import 'chess_pieces.dart';

/// Taxta ranglari.
const kBoardLight = Color(0xFFFFFFF3);
const kBoardDark = Color(0xFF84969E);

/// Taxtadagi dona. Yurganda o'zi (id) saqlanib qoladi — shuning uchun oddiy yurish,
/// rokirovka (shoh ham, rux ham) va qaytarish bir xil silliq animatsiya bilan ko'rinadi.
class _Token {
  final int id;
  String piece;
  int sq;

  /// Oxirgi o'zgarishda siljiganmi (siljiyotgan dona boshqalarning ustida chiziladi).
  bool moved = false;

  /// Taxtaga keyin paydo bo'lgan (qaytarishda urilgan dona joyiga qaytadi).
  final bool popIn;

  _Token(this.id, this.piece, this.sq, {this.popIn = false});
}

/// Urilgan dona: yurgan dona yetib borguncha ko'rinib turadi, keyin yo'qoladi.
class _Ghost {
  final int id;
  final String piece;
  final int sq;
  const _Ghost(this.id, this.piece, this.sq);
}

/// Stiker: katak rangi va burchakdagi belgisi ([icon] yoki [text]).
class _Accent {
  final Color color;
  final IconData? icon;
  final String? text;
  const _Accent(this.color, {this.icon, this.text});

  bool get hasBadge => icon != null || text != null;

  /// Yurish hali baholanmagan — belgisiz.
  static const plain = _Accent(Color(0xFFFFEE8A));

  /// Mot bo'lgan shoh.
  static const mated = _Accent(Color(0xFFE5203A), text: '#');

  static _Accent of(MoveMark? mark) => switch (mark) {
        null => plain,
        MoveMark.book => const _Accent(Color(0xFFFF9950), icon: Icons.menu_book_rounded),
        MoveMark.brilliant => const _Accent(Color(0xFF2CC9B5), text: '!!'),
        MoveMark.great => const _Accent(Color(0xFF5FA8E8), text: '!'),
        MoveMark.best => const _Accent(Color(0xFF78DD6C), icon: Icons.star_rounded),
        MoveMark.excellent => const _Accent(Color(0xFF9BD65B), icon: Icons.thumb_up_rounded),
        MoveMark.good => const _Accent(Color(0xFFA9CC8E), icon: Icons.check_rounded),
        MoveMark.inaccuracy => const _Accent(Color(0xFFF5CE3E), text: '?!'),
        MoveMark.mistake => const _Accent(Color(0xFFFF8A2B), text: '?'),
        MoveMark.miss => const _Accent(Color(0xFFFF6F61), icon: Icons.close_rounded),
        MoveMark.blunder => const _Accent(Color(0xFFF0303F), text: '??'),
      };
}

/// Animatsiyali shaxmat taxtasi. Ota-ekran har qayta chizilganda [game] bilan solishtiradi
/// va o'zgargan donalarni joyiga siljitadi.
class ChessBoardView extends StatefulWidget {
  final ChessGame game;
  final bool flipped;
  final int? selected;
  final ValueChanged<int> onTap;

  /// Oxirgi yurish bahosi (hali hisoblanmagan bo'lsa null).
  final MoveMark? mark;

  const ChessBoardView({
    super.key,
    required this.game,
    required this.onTap,
    this.flipped = false,
    this.selected,
    this.mark,
  });

  @override
  State<ChessBoardView> createState() => _ChessBoardViewState();
}

class _ChessBoardViewState extends State<ChessBoardView> {
  var _tokens = <_Token>[];
  final _ghosts = <_Ghost>[];
  int _nextId = 0;
  int _seenMoves = 0;

  /// Taxta aylantirilganda donalar siljimaydi — birdan almashadi.
  bool _instant = false;

  /// Yurish effekti (uchqunlar, belgi) raqami; qaytarishda effekt ko'rsatilmaydi.
  int _fx = 0;
  bool _fxOn = false;
  bool _fxCapture = false;

  @override
  void initState() {
    super.initState();
    _seenMoves = widget.game.moveCount;
    final board = widget.game.board;
    for (var sq = 0; sq < 64; sq++) {
      if (board[sq].isNotEmpty) _tokens.add(_Token(_nextId++, board[sq], sq));
    }
  }

  @override
  void didUpdateWidget(covariant ChessBoardView old) {
    super.didUpdateWidget(old);
    _instant = old.flipped != widget.flipped;
    _sync();
  }

  static int _dist(int a, int b) =>
      max((a ~/ 8 - b ~/ 8).abs(), (a % 8 - b % 8).abs());

  /// Donalarni o'yin holatiga moslash.
  void _sync() {
    final board = widget.game.board;
    final count = widget.game.moveCount;
    final pieces = board.where((p) => p.isNotEmpty).length;
    if (count == _seenMoves &&
        _tokens.length == pieces &&
        _tokens.every((t) => board[t.sq] == t.piece)) {
      return;
    }
    final forward = count > _seenMoves;
    _seenMoves = count;

    final free = <_Token>[]; // joyidan ketgan yoki urilgan donalar
    final taken = <int>{};
    for (final t in _tokens) {
      t.moved = false;
      if (board[t.sq] == t.piece) {
        taken.add(t.sq);
      } else {
        free.add(t);
      }
    }
    final need = [
      for (var sq = 0; sq < 64; sq++)
        if (board[sq].isNotEmpty && !taken.contains(sq)) sq,
    ];

    void assign(bool Function(String old, String now) match) {
      for (final sq in [...need]) {
        _Token? best;
        for (final t in free) {
          if (!match(t.piece, board[sq])) continue;
          if (best == null || _dist(t.sq, sq) < _dist(best.sq, sq)) best = t;
        }
        if (best == null) continue;
        best.piece = board[sq];
        best.sq = sq;
        best.moved = true;
        free.remove(best);
        need.remove(sq);
      }
    }

    assign((old, now) => old == now);
    // Piyodaning aylanishi (yoki aylanishni qaytarish): bitta dona, turi o'zgaradi
    assign((old, now) =>
        isWhitePiece(old) == isWhitePiece(now) &&
        (old.toLowerCase() == 'p') != (now.toLowerCase() == 'p'));

    _tokens.removeWhere(free.contains);
    for (final sq in need) {
      _tokens.add(_Token(_nextId++, board[sq], sq, popIn: true));
    }
    _tokens = [
      for (final t in _tokens)
        if (!t.moved) t,
      for (final t in _tokens)
        if (t.moved) t,
    ];

    if (forward) {
      for (final t in free) {
        _ghosts.add(_Ghost(t.id, t.piece, t.sq));
      }
      _fx++;
    } else {
      _ghosts.clear();
    }
    _fxOn = forward;
    _fxCapture = free.isNotEmpty;
    // "Tiq" — dona katakka qo'nganda (siljish 340 ms davom etadi)
    if (forward) Sfx.play(_fxCapture ? 'capture' : 'move', delay: 0.29);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final legal = g.legalMoves();
    final check = g.inCheck();
    final mate = check && legal.isEmpty;
    final last = g.lastMove;
    final accent = _Accent.of(widget.mark);
    final targets = {
      for (final m in legal)
        if (m.from == widget.selected) m.to: m,
    };

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: const Color(0xFF3A4850),
        border: Border.all(color: const Color(0xFF566871)),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 12)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth / 8;
          Offset pos(int sq) {
            final k = widget.flipped ? 63 - sq : sq;
            return Offset((k % 8) * s, (k ~/ 8) * s);
          }

          return Stack(children: [
            for (var sq = 0; sq < 64; sq++) _square(sq, pos(sq), s),
            // Oxirgi yurish, shax va tanlangan katak — yumshoq nur bilan
            if (last != null) ...[
              _glow('from-$_fx-$last', pos(last.from), s, accent.color, 0.55),
              _glow('to-$_fx-$last', pos(last.to), s, accent.color, 0.9),
            ],
            if (check)
              _glow('check-$_fx', pos(g.kingSquare(g.turn)), s,
                  const Color(0xFFFF1F3D), mate ? 1 : 0.8),
            if (widget.selected case final sel?)
              _glow('sel-$sel', pos(sel), s, const Color(0xFF8FE39A), 0.75),
            for (var k = 0; k < 8; k++) ..._coords(k, s),
            for (final m in targets.values) _target(m, pos(m.to), s),
            for (final p in _ghosts)
              _GhostPiece(
                key: ValueKey('ghost-${p.id}'),
                piece: p.piece,
                at: pos(p.sq),
                size: s,
                onGone: () {
                  if (mounted) setState(() => _ghosts.remove(p));
                },
              ),
            for (final t in _tokens)
              _PieceToken(
                key: ValueKey('piece-${t.id}'),
                piece: t.piece,
                at: pos(t.sq),
                size: s,
                selected: t.sq == widget.selected,
                animate: !_instant,
                popIn: t.popIn,
              ),
            if (last != null && _fxOn) _sparkles(pos(last.to), s, accent.color),
            if (last != null && accent.hasBadge)
              _badge('badge-$_fx-$last', pos(last.to), s, accent,
                  // Kitob yurishi darhol ma'lum — dona yetib borishini kutadi
                  wait: widget.mark == MoveMark.book),
            if (mate) ...[
              _badge('mated-$_fx', pos(g.kingSquare(g.turn)), s, _Accent.mated, wait: true),
              _winner(pos(g.kingSquare(g.turn == 'w' ? 'b' : 'w')), s),
            ],
          ]);
        }),
      ),
    );
  }

  Widget _square(int sq, Offset p, double s) {
    final light = (sq ~/ 8 + sq % 8).isEven;
    return Positioned(
      left: p.dx,
      top: p.dy,
      width: s,
      height: s,
      child: GestureDetector(
        key: ValueKey('sq-${squareName(sq)}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onTap(sq),
        child: ColoredBox(color: light ? kBoardLight : kBoardDark),
      ),
    );
  }

  Widget _glow(String key, Offset p, double s, Color color, double strength) => Positioned(
        key: ValueKey(key),
        left: p.dx,
        top: p.dy,
        width: s,
        height: s,
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 260),
            builder: (_, v, _) => DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: strength * v),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.5 * strength * v),
                    blurRadius: s * 0.45,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  /// Chetdagi harf va raqamlar.
  List<Widget> _coords(int k, double s) {
    final file = widget.flipped ? 7 - k : k;
    final rank = widget.flipped ? k + 1 : 8 - k;
    TextStyle style(bool light) => TextStyle(
        fontSize: s * 0.19,
        height: 1.1,
        fontWeight: FontWeight.w800,
        color: light ? const Color(0xFF7F919A) : const Color(0xFFF4F6EE));
    return [
      Positioned(
        left: 2,
        top: k * s + 1,
        child: IgnorePointer(child: Text('$rank', style: style(k.isEven))),
      ),
      Positioned(
        right: (7 - k) * s + 2,
        bottom: 1,
        child: IgnorePointer(child: Text('abcdefgh'[file], style: style(k.isOdd))),
      ),
    ];
  }

  /// Yurish mumkin bo'lgan katak belgisi (rokirovkada — qal'a).
  Widget _target(ChessMove m, Offset p, double s) {
    final capture = widget.game.board[m.to].isNotEmpty || m.enPassant;
    return Positioned(
      left: p.dx,
      top: p.dy,
      width: s,
      height: s,
      child: IgnorePointer(
        child: Center(
          child: m.castle
              ? Icon(Icons.castle_rounded, size: s * 0.46, color: const Color(0xAA2F7FBF))
              : capture
                  ? Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x66222B31), width: s * 0.08),
                      ),
                    )
                  : Container(
                      width: s * 0.3,
                      height: s * 0.3,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle, color: Color(0x59222B31)),
                    ),
        ),
      ),
    );
  }

  Widget _sparkles(Offset p, double s, Color color) => Positioned(
        key: ValueKey('sparkles-$_fx'),
        left: p.dx - s,
        top: p.dy - s,
        width: s * 3,
        height: s * 3,
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1000),
            builder: (_, v, _) => CustomPaint(
              painter: _SparklePainter(v, color, _fxCapture ? 18 : 11, _fx),
            ),
          ),
        ),
      );

  /// Mot: yutgan shoh tepasidagi "WINNER" yorlig'i.
  Widget _winner(Offset p, double s) {
    final w = s * 2.2, h = s * 0.48;
    return Positioned(
      key: const ValueKey('winner'),
      left: (p.dx + s / 2 - w / 2).clamp(1.0, s * 8 - w - 1),
      top: max(p.dy - h * 0.7, 1.0),
      width: w,
      height: h,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          curve: const Interval(0.4, 1, curve: Curves.elasticOut),
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(h),
              gradient: const LinearGradient(colors: [Color(0xFFFFD75E), Color(0xFFF09A1A)]),
              border: Border.all(color: Colors.white, width: max(1.2, s * 0.035)),
              boxShadow: const [BoxShadow(color: Color(0xAAFFB52E), blurRadius: 14)],
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: s * 0.14, vertical: s * 0.05),
              child: const FittedBox(
                child: Row(
                  children: [
                    Icon(Icons.emoji_events_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 4),
                    Text('WINNER',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String key, Offset p, double s, _Accent accent, {bool wait = false}) {
    final d = s * 0.5;
    return Positioned(
      key: ValueKey(key),
      // Katakning yuqori o'ng burchagida, taxtadan chiqib ketmaydi
      left: min(p.dx + s * 0.66, s * 8 - d - 1),
      top: max(p.dy - s * 0.18, 1.0),
      width: d,
      height: d,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: _fxOn ? 0 : 1, end: 1),
          duration: Duration(milliseconds: wait ? 620 : 320),
          curve: wait ? const Interval(0.45, 1, curve: Curves.easeOutBack) : Curves.easeOutBack,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color.lerp(accent.color, Colors.black, 0.16),
              border: Border.all(color: Colors.white, width: max(1.2, s * 0.035)),
              boxShadow: const [
                BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2)),
              ],
            ),
            child: accent.text == null
                ? Icon(accent.icon, color: Colors.white, size: d * 0.6)
                : Padding(
                    padding: EdgeInsets.all(d * 0.12),
                    child: FittedBox(
                      child: Text(accent.text!,
                          style: const TextStyle(
                              color: Colors.white, height: 1.1, fontWeight: FontWeight.w900)),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Bitta dona: yangi katakka biroz ko'tarilib, silliq siljiydi.
class _PieceToken extends StatefulWidget {
  final String piece;
  final Offset at;
  final double size;
  final bool selected;
  final bool animate;
  final bool popIn;

  const _PieceToken({
    super.key,
    required this.piece,
    required this.at,
    required this.size,
    required this.selected,
    required this.animate,
    required this.popIn,
  });

  @override
  State<_PieceToken> createState() => _PieceTokenState();
}

class _PieceTokenState extends State<_PieceToken> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late Offset _from;

  @override
  void initState() {
    super.initState();
    _from = widget.at;
    _c = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 340), value: 1);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Offset _at(Offset to) =>
      Offset.lerp(_from, to, Curves.easeInOutCubic.transform(_c.value))!;

  @override
  void didUpdateWidget(covariant _PieceToken old) {
    super.didUpdateWidget(old);
    if (old.at == widget.at) return;
    if (widget.animate && old.size == widget.size) {
      _from = _at(old.at); // yo'lda bo'lsa — turgan joyidan davom etadi
      _c.forward(from: 0);
    } else {
      _from = widget.at;
      _c.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final o = _at(widget.at);
        final lift = sin(pi * _c.value);
        return Positioned(
          left: o.dx,
          top: o.dy - lift * s * 0.12,
          width: s,
          height: s,
          child: Transform.scale(scale: 1 + 0.15 * lift, child: child),
        );
      },
      child: IgnorePointer(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: widget.popIn ? 0 : 1, end: 1),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: AnimatedScale(
              scale: widget.selected ? 1.12 : 1,
              duration: const Duration(milliseconds: 120),
              child: ChessPiece(piece: widget.piece, size: s),
            ),
          ),
        ),
      ),
    );
  }
}

class _GhostPiece extends StatelessWidget {
  final String piece;
  final Offset at;
  final double size;
  final VoidCallback onGone;

  const _GhostPiece({
    super.key,
    required this.piece,
    required this.at,
    required this.size,
    required this.onGone,
  });

  @override
  Widget build(BuildContext context) => Positioned(
        left: at.dx,
        top: at.dy,
        width: size,
        height: size,
        child: IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: const Duration(milliseconds: 420),
            curve: const Interval(0.5, 1, curve: Curves.easeIn),
            onEnd: onGone,
            builder: (_, v, child) => Opacity(
              opacity: v.clamp(0, 1),
              child: Transform.scale(scale: 0.6 + 0.4 * v, child: child),
            ),
            child: ChessPiece(piece: piece, size: size),
          ),
        ),
      );
}

/// Dona qo'nganda katak atrofida sochiladigan uchqunlar.
class _SparklePainter extends CustomPainter {
  final double t;
  final Color color;
  final int count;
  final int seed;
  _SparklePainter(this.t, this.color, this.count, this.seed);

  @override
  void paint(Canvas canvas, Size size) {
    // Dona yetib borgach boshlanadi
    final v = ((t - 0.28) / 0.72).clamp(0.0, 1.0);
    if (v == 0 || v == 1) return;
    final rnd = Random(seed);
    final c = size.center(Offset.zero);
    final s = size.width / 3;
    for (var k = 0; k < count; k++) {
      final angle = (k + rnd.nextDouble() * 0.8) / count * 2 * pi;
      final reach = s * (0.55 + 0.75 * rnd.nextDouble());
      final r = s * (0.03 + 0.045 * rnd.nextDouble()) * (1 - v * 0.6);
      final d = s * 0.35 + reach * Curves.easeOutCubic.transform(v);
      final p = c + Offset(cos(angle) * d, sin(angle) * d);
      final paint = Paint()
        ..color = (k.isEven ? Colors.white : color).withValues(alpha: 1 - v);
      if (k % 3 == 0) {
        // To'rt qirrali yulduzcha
        final q = r * 2.2, i = r * 0.6;
        canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - q)
            ..lineTo(p.dx + i, p.dy - i)
            ..lineTo(p.dx + q, p.dy)
            ..lineTo(p.dx + i, p.dy + i)
            ..lineTo(p.dx, p.dy + q)
            ..lineTo(p.dx - i, p.dy + i)
            ..lineTo(p.dx - q, p.dy)
            ..lineTo(p.dx - i, p.dy - i)
            ..close(),
          paint,
        );
      } else {
        canvas.drawCircle(p, r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter old) => old.t != t;
}
