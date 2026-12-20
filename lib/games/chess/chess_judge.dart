import 'dart:math';

import 'chess_game.dart';

/// Yurish sifati — taxtadagi stiker shunga qarab chiqadi.
enum MoveMark {
  /// 📖 debyut kitobidagi yurish
  book,

  /// !! to'g'ri qurbon
  brilliant,

  /// ! yagona kuchli yurish
  great,

  /// ★ eng yaxshisi
  best,

  /// 👍 deyarli eng yaxshisi
  excellent,

  /// ✓ yaxshi
  good,

  /// ?! noaniq
  inaccuracy,

  /// ? xato
  mistake,

  /// ✕ matni o'tkazib yubordi
  miss,

  /// ?? qo'pol xato
  blunder,
}

/// Oxirgi yurishni baholaydi: uni o'sha holatdagi boshqa yurishlar bilan solishtiradi.
///
/// Hisob bo'laklab qilinadi ([work]) — ekran qotib qolmaydi. Tasodif yo'q,
/// shuning uchun onlayn o'yinda ikkala telefonda ham bir xil stiker chiqadi.
class MoveJudge {
  final ChessGame _g;
  late final ChessMove _last;
  late final int _legalCount;
  late final List<ChessMove> _rest;
  int? _played;
  int _other = -ChessGame.infinity;
  int _next = 0;

  /// [game] da kamida bitta yurish qilingan bo'lishi kerak.
  MoveJudge(ChessGame game) : _g = game.copy() {
    _last = _g.lastMove!;
    _g.undo();
    final legal = _g.legalMoves();
    _legalCount = legal.length;
    _rest = _g.ordered(legal.where((m) => m != _last));
  }

  /// [budget] atrofida ishlaydi. Tayyor bo'lsa — natija, aks holda null (yana chaqiring).
  MoveMark? work([Duration budget = const Duration(milliseconds: 8)]) {
    if (_legalCount == 1) return MoveMark.good; // boshqa yurish yo'q edi
    final clock = Stopwatch()..start();
    do {
      final played = _played;
      if (played == null) {
        _played = _g.scoreAfter(_last);
      } else if (_next < _rest.length) {
        _other = max(_other, _g.scoreAfter(_rest[_next++], alpha: _other));
      } else {
        return _grade(played);
      }
    } while (clock.elapsed < budget);
    return null;
  }

  /// Yutish ehtimoli (0–100): katta ustunlikda bir piyoda farqi ahamiyatsiz bo'ladi.
  static double _win(int score) =>
      100 / (1 + exp(-0.00368208 * score.clamp(-1500, 1500)));

  MoveMark _grade(int played) {
    const mate = 90000;
    final other = _other;
    if (played > mate) {
      final now = played >= 99999; // shu yurishning o'zi mat
      return !now && _g.isSacrifice(_last) ? MoveMark.brilliant : MoveMark.best;
    }
    if (played < -mate && other > -mate) return MoveMark.blunder;
    if (other > mate) return MoveMark.miss;

    final loss = _win(max(played, other)) - _win(played);
    if (loss <= 2 && played > -100 && other < 700 && _g.isSacrifice(_last)) {
      return MoveMark.brilliant;
    }
    if (loss <= 0) {
      final quiet = _g.board[_last.to].isEmpty && !_last.enPassant;
      final only = _win(played) - _win(other) >= 10;
      return quiet && only && played > -150 ? MoveMark.great : MoveMark.best;
    }
    if (loss < 2) return MoveMark.excellent;
    if (loss < 5) return MoveMark.good;
    if (loss < 10) return MoveMark.inaccuracy;
    if (loss < 20) return MoveMark.mistake;
    return MoveMark.blunder;
  }
}
