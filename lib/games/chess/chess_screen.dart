import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../telegram/telegram.dart';
import '../../ui/kit.dart';
import '../../ui/online_undo.dart';
import '../../ui/setup.dart';
import '../../ui/sfx.dart';
import 'chess_board.dart';
import 'chess_book.dart';
import 'chess_game.dart';
import 'chess_judge.dart';
import 'chess_pieces.dart';
import '../../net/online_match.dart';

/// Sozlamalar: rangingiz va kompyuter darajasi.
Future<({String humanColor, int level})?> showChessSetup(BuildContext context) {
  var color = 'w';
  var level = 2;
  const gold = Color(0xFFE8C07A);
  return showGameSetup(
    context,
    title: 'Shaxmat',
    colors: const [Color(0xFFE8C07A), Color(0xFF8E5A2B)],
    onStart: () => (humanColor: color, level: level),
    builder: (ctx, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SetupLabel('Siz qaysi rangda'),
        ChoiceRow(children: [
          ChoiceCard(
            selected: color == 'w',
            color: gold,
            icon: const ChessPiece(piece: 'K', size: 44, onDark: true),
            label: 'Oq',
            hint: 'birinchi yurasiz',
            onTap: () => setState(() => color = 'w'),
          ),
          ChoiceCard(
            selected: color == 'b',
            color: gold,
            icon: const ChessPiece(piece: 'k', size: 44, onDark: true),
            label: 'Qora',
            onTap: () => setState(() => color = 'b'),
          ),
        ]),
        const SizedBox(height: 10),
        const SetupLabel('Kompyuter — smaylikni suring'),
        DifficultyRope(value: level, onChanged: (v) => setState(() => level = v)),
      ],
    ),
  );
}

class ChessScreen extends StatefulWidget {
  final bool vsAi;
  final String humanColor;
  final int level;

  /// Tayyor pozitsiya (test va ekran rasmlari uchun).
  final ChessGame? initialGame;

  /// Onlayn o'yin (do'st bilan). Bo'lsa — raqib yurishlari serverdan keladi.
  final OnlineMatch? online;

  const ChessScreen({
    super.key,
    this.vsAi = false,
    this.humanColor = 'w',
    this.level = 2,
    this.initialGame,
    this.online,
  });

  @override
  State<ChessScreen> createState() => _ChessScreenState();
}

class _ChessScreenState extends State<ChessScreen> {
  late ChessGame _game = widget.initialGame ?? ChessGame();
  int? _selected;
  bool _thinking = false;
  late bool _flipped = widget.online != null ? _myColor == 'b' : widget.vsAi && widget.humanColor == 'b';

  bool get _aiTurn => widget.vsAi && _game.turn != widget.humanColor;

  // ---- onlayn
  OnlineMatch? get _online => widget.online;

  /// Onlayn o'yinda mening rangim: birinchi yuruvchi — oq.
  String get _myColor => _online == null ? 'w' : (_online!.iAmFirst ? 'w' : 'b');

  /// Taxtaga qo'yilgan yurishlar (o'zimniki serverdan qaytmasidan oldin qo'shiladi).
  final _log = <String>[];

  /// Serverdan oxirgi marta kelgan yurishlar soni.
  int _serverCount = 0;
  bool _endSent = false;

  bool get _waitingOpponent => _online != null && _game.turn != _myColor;

  // ---- stikerlar
  /// Baholangan yurishlar: yurishlar ketma-ketligi -> oxirgi yurish bahosi.
  final _marks = <String, MoveMark>{};
  Timer? _judgeTimer;

  /// Baholash ketayotgan bo'lsa — tugaganda bajariladi (kompyuter shuni kutadi).
  Completer<void>? _judged;

  String get _line => _game.uciMoves.join(' ');

  /// Mot bo'lganda natija oynasi biroz kech chiqadi — taxtada "WINNER" ko'rinib qolsin.
  bool _showEnd = false;
  Timer? _endTimer;

  /// Taxtada yurish qilindi yoki qaytarildi.
  void _afterMove() {
    _judgeLast();
    if (_game.result == ChessResult.playing) {
      _endTimer?.cancel();
      _endTimer = null;
      _showEnd = false;
    } else if (_game.result != ChessResult.checkmate) {
      _showEnd = true;
    } else if (!_showEnd) {
      _endTimer ??= Timer(const Duration(milliseconds: 2400), () {
        _endTimer = null;
        if (mounted) setState(() => _showEnd = true);
      });
    }
  }

  void _stopJudge() {
    _judgeTimer?.cancel();
    _judgeTimer = null;
    _judged?.complete();
    _judged = null;
  }

  void _judgeLast() {
    _stopJudge();
    if (!_game.canUndo) return;
    final line = _line;
    if (_marks.containsKey(line)) return;
    if (isBookPosition(_game)) {
      _marks[line] = MoveMark.book;
      return;
    }
    final judge = MoveJudge(_game);
    _judged = Completer<void>();
    void tick() {
      if (!mounted) return;
      final mark = judge.work();
      if (mark == null) {
        _judgeTimer = Timer(Duration.zero, tick);
        return;
      }
      setState(() => _marks[line] = mark);
      _stopJudge();
    }

    // Avval dona joyiga silliq yetib borsin
    _judgeTimer = Timer(const Duration(milliseconds: 360), tick);
  }

  void _syncOnline() {
    final o = _online;
    if (o == null) return;
    final moves = o.moves.value;
    var changed = false;

    var common = 0;
    while (common < _log.length && common < moves.length && _log[common] == moves[common]) {
      common++;
    }
    // O'z yurishim hali serverga yetib bormagan — kutamiz
    final pending = common == moves.length && moves.length >= _serverCount;
    _serverCount = moves.length;
    // Yurish qaytarilgan (raqib rozi bo'lgan) — umumiy joygacha ortga
    while (!pending && _log.length > common) {
      _game.undo();
      _log.removeLast();
      changed = true;
    }
    while (_log.length < moves.length) {
      final m = moves[_log.length];
      final move = _game.legalMoves().where((x) => x.toString() == m).firstOrNull;
      if (move == null) break; // tushunarsiz yurish — kutamiz
      _game.play(move);
      _log.add(m);
      changed = true;
    }
    if (changed) {
      HapticFeedback.selectionClick();
      setState(() => _selected = null);
      _afterMove();
    }
    _checkEnd();
  }

  void _checkEnd() {
    if (_online != null && !_endSent && _game.result != ChessResult.playing) {
      _endSent = true;
      _online!.end();
    }
  }

  void _onLeft() => setState(() {});

  @override
  void didUpdateWidget(covariant ChessScreen old) {
    super.didUpdateWidget(old);
    if (old.online != widget.online) {
      old.online?.moves.removeListener(_syncOnline);
      old.online?.left.removeListener(_onLeft);
      widget.online?.moves.addListener(_syncOnline);
      widget.online?.left.addListener(_onLeft);
    }
  }

  @override
  void dispose() {
    _online?.moves.removeListener(_syncOnline);
    _online?.left.removeListener(_onLeft);
    _stopJudge();
    _endTimer?.cancel();
    super.dispose();
  }

  static const _levelNames = {1: 'Oson', 2: "O'rta", 3: 'Qiyin'};

  @override
  void initState() {
    super.initState();
    _online?.moves.addListener(_syncOnline);
    _online?.left.addListener(_onLeft);
    if (_online != null) WidgetsBinding.instance.addPostFrameCallback((_) => _syncOnline());
    _showEnd = _game.result != ChessResult.playing;
    _judgeLast();
    _maybeAi();
  }

  Future<void> _maybeAi() async {
    if (!_aiTurn || _game.result != ChessResult.playing) return;
    setState(() => _thinking = true);
    // Donam joyiga yetib borsin, stikeri va "o'ylayapti" ko'rinsin, keyin hisoblaymiz
    final game = _game;
    final judged = _judged;
    if (judged != null) {
      await judged.future;
      if (!mounted || game != _game) return;
    }
    await Future.delayed(Duration(milliseconds: judged == null ? 450 : 650));
    if (!mounted || game != _game) return; // shu orada qaytadan boshlangan
    final m = game.bestMove(widget.level);
    if (m != null) game.play(m);
    HapticFeedback.selectionClick();
    setState(() => _thinking = false);
    _afterMove();
  }

  Future<void> _tap(int sq) async {
    if (_thinking || _aiTurn || _waitingOpponent || _game.result != ChessResult.playing) return;
    if (_online?.left.value != null) return;
    final piece = _game.board[sq];
    final mine = piece.isNotEmpty && (isWhitePiece(piece) == (_game.turn == 'w'));
    final sel = _selected;

    if (sel != null) {
      // Rokirovka: shohni tanlab, o'z ruxini bossa ham bo'ladi
      final options = _game
          .legalMoves()
          .where((m) => m.from == sel && (m.to == sq || (m.castle && _rookOf(m) == sq)))
          .toList();
      if (options.isNotEmpty) {
        var move = options.first;
        if (options.length > 1) {
          // Piyoda aylanishi — qaysi dona?
          final promo = await _askPromotion();
          if (promo == null || !mounted) return;
          move = options.firstWhere((m) => m.promo == promo);
        }
        // Oyna ochiq turganda yurish qaytarilgan bo'lishi mumkin
        if (_waitingOpponent || !_game.play(move)) return;
        Telegram.haptic();
        HapticFeedback.selectionClick();
        setState(() => _selected = null);
        _afterMove();
        if (_online != null) {
          _log.add(move.toString());
          _online!.send(move.toString());
          _checkEnd();
        }
        _maybeAi();
        return;
      }
    }
    setState(() => _selected = mine && sq != sel ? sq : null);
  }

  /// Rokirovkada qatnashadigan rux katagi.
  static int _rookOf(ChessMove m) => m.to > m.from ? m.from + 3 : m.from - 4;

  Future<String?> _askPromotion() {
    final white = _game.turn == 'w';
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Qaysi donaga aylansin?'),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final p in ['q', 'r', 'b', 'n'])
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.pop(ctx, p),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChessPiece(piece: white ? p.toUpperCase() : p, size: 56, onDark: true),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _undo() {
    if (_thinking) return;
    setState(() {
      _game.undo();
      // Kompyuterga qarshi — o'z yurishingizgacha qaytadi
      if (widget.vsAi && _aiTurn) _game.undo();
      _selected = null;
    });
    _afterMove();
  }

  void _restart() {
    setState(() {
      _game = ChessGame();
      _selected = null;
      _thinking = false;
    });
    _afterMove();
    _maybeAi();
  }

  String _status() {
    final r = _game.result;
    final side = _game.turn == 'w' ? 'Oq' : 'Qora';
    final other = _game.turn == 'w' ? 'Qora' : 'Oq';
    return switch (r) {
      ChessResult.checkmate => 'Mat! $other yutdi',
      ChessResult.stalemate => 'Pat — durang',
      ChessResult.fiftyMoves => 'Durang (50 yurish qoidasi)',
      ChessResult.repetition => 'Durang (uch marta takrorlandi)',
      ChessResult.material => "Durang (matga dona yetmaydi)",
      ChessResult.playing => _thinking
          ? 'Kompyuter navbati'
          : _online != null
              ? (_waitingOpponent
                  ? 'Raqib navbati${_game.inCheck() ? ' — SHAX!' : ''}'
                  : 'Sizning navbatingiz${_game.inCheck() ? ' — SHAX!' : ''}')
              : '$side navbati${_game.inCheck() ? ' — SHAX!' : ''}',
    };
  }

  /// Material ustunligi (oq tomonidan).
  int _material() {
    const v = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9, 'k': 0};
    var s = 0;
    for (final p in _game.board) {
      if (p.isEmpty) continue;
      s += (isWhitePiece(p) ? 1 : -1) * v[p.toLowerCase()]!;
    }
    return s;
  }

  String _playerName(String color) {
    final o = _online;
    if (o != null) {
      final uid = color == 'w' ? o.first : o.players.firstWhere((p) => p.$1 != o.first).$1;
      return uid == o.myUid ? '${o.nameOf(uid)} (siz)' : o.nameOf(uid);
    }
    if (widget.vsAi && color != widget.humanColor) {
      return 'Kompyuter (${_levelNames[widget.level]})';
    }
    if (widget.vsAi) return 'Siz';
    return color == 'w' ? 'Oq' : 'Qora';
  }

  Widget _playerBar(String color) {
    final active = _game.turn == color && _game.result == ChessResult.playing;
    // Shu tomon urib olgan donalar — raqib donalari
    final captured = _game.capturedPieces(color == 'w' ? 'b' : 'w');
    final adv = _material() * (color == 'w' ? 1 : -1);
    final isAi = widget.vsAi && color != widget.humanColor;
    final thinking = active &&
        (isAi ? _thinking : _online != null && color != _myColor && _online!.left.value == null);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: active ? Colors.white.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.04),
        border: Border.all(
          color: active ? const Color(0xFFE8C07A) : Colors.white12,
          width: active ? 1.6 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: color == 'w' ? kBoardLight : kBoardDark,
              border: Border.all(color: Colors.white24),
            ),
            child: Center(
              child: isAi
                  ? const Icon(Icons.smart_toy_rounded, size: 22, color: Color(0xFFE8C07A))
                  : ChessPiece(piece: color == 'w' ? 'K' : 'k', size: 30),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_playerName(color),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600)),
                SizedBox(
                  height: 18,
                  child: Row(
                    children: [
                      for (final p in captured)
                        Align(widthFactor: 0.62, child: ChessPiece(piece: p, size: 18, onDark: true)),
                      if (adv > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text('+$adv',
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (thinking) const ThinkingHint(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moves = _game.san;
    final top = _flipped ? 'w' : 'b';
    final bottom = _flipped ? 'b' : 'w';
    final result = _game.result;
    final check = _game.inCheck() && result == ChessResult.playing;

    return GameScaffold(
      title: 'Shaxmat',
      palette: GamePalette.chess,
      actions: [
        if (_online == null)
          IconButton(
              tooltip: 'Yurishni qaytarish',
              icon: const Icon(Icons.undo_rounded),
              onPressed: _game.canUndo && !_thinking ? _undo : null)
        else
          OnlineUndoButton(match: _online!, playing: result == ChessResult.playing),
        if (Sfx.available)
          IconButton(
              tooltip: Sfx.muted ? 'Tovushni yoqish' : "Tovushni o'chirish",
              visualDensity: VisualDensity.compact,
              icon: Icon(Sfx.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
              onPressed: () {
                setState(() => Sfx.muted = !Sfx.muted);
                Sfx.play('move'); // yoqilganda namuna
              }),
        IconButton(
            tooltip: 'Taxtani aylantirish',
            icon: const Icon(Icons.screen_rotation_alt_rounded),
            onPressed: () => setState(() => _flipped = !_flipped)),
        if (_online == null)
          IconButton(
              tooltip: 'Qaytadan',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _restart),
      ],
      body: Stack(
        children: [
          LayoutBuilder(builder: (context, box) {
            final board = min(box.maxWidth - 12, box.maxHeight - 200);
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _playerBar(top),
                const SizedBox(height: 8),
                SizedBox(
                  width: board,
                  height: board,
                  child: ChessBoardView(
                    game: _game,
                    flipped: _flipped,
                    selected: _selected,
                    mark: _marks[_line],
                    onTap: _tap,
                  ),
                ),
                const SizedBox(height: 8),
                _playerBar(bottom),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    key: ValueKey(_status()),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: check
                          ? Colors.red.withValues(alpha: 0.35)
                          : Colors.black.withValues(alpha: 0.3),
                    ),
                    child: Text(_status(),
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: check ? FontWeight.w900 : FontWeight.w700,
                        )),
                  ),
                ),
                const SizedBox(height: 8),
                // Yurishlar tarixi
                SizedBox(
                  height: 26,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Center(
                        child: Text(
                          [
                            for (var i = 0; i < moves.length; i += 2)
                              '${i ~/ 2 + 1}. ${moves[i]}${i + 1 < moves.length ? ' ${moves[i + 1]}' : ''}',
                          ].join('   '),
                          style: const TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
          if (_online != null && result == ChessResult.playing)
            Positioned(left: 12, right: 12, bottom: 12, child: OnlineUndoPanel(match: _online!)),
          if (result == ChessResult.playing ? _online?.left.value != null : _showEnd)
            Positioned.fill(
              child: WinOverlay(
                title: _online?.left.value != null && result == ChessResult.playing
                    ? 'Raqib chiqib ketdi'
                    : result == ChessResult.checkmate
                        ? (_online == null ? 'Mat!' : (_game.turn != _myColor ? 'Siz yutdingiz!' : 'Mat — yutqazdingiz'))
                        : 'Durang',
                subtitle: _online?.left.value != null && result == ChessResult.playing ? 'Siz yutdingiz' : _status(),
                confetti: result == ChessResult.checkmate && (_online == null || _game.turn != _myColor),
                color: const Color(0xFFE8C07A),
                actions: [
                  GameButton(
                    label: "Yana o'ynash",
                    icon: Icons.replay_rounded,
                    colors: const [Color(0xFFE8C07A), Color(0xFFB07A3A)],
                    onPressed: _online != null ? _online!.again : _restart,
                  ),
                  GameButton(
                    label: 'Bosh menyu',
                    outlined: true,
                    colors: const [Colors.white70, Colors.white70],
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
