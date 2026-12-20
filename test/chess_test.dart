import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oyinim/games/chess/chess_book.dart';
import 'package:oyinim/games/chess/chess_screen.dart';
import 'package:oyinim/games/chess/chess_game.dart';
import 'package:oyinim/games/chess/chess_judge.dart';
import 'package:oyinim/games/chess/chess_pieces.dart';

void main() {
  group('Perft (yurish generatorining rasmiy raqamlari)', () {
    test("boshlang'ich pozitsiya: 20 / 400 / 8902", () {
      final g = ChessGame();
      expect(g.perft(1), 20);
      expect(g.perft(2), 400);
      expect(g.perft(3), 8902);
    });

    test('Kiwipete (rokirovka, en passant, aylanish): 48 / 2039', () {
      final g = ChessGame(
          'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1');
      expect(g.perft(1), 48);
      expect(g.perft(2), 2039);
    });

    test('3-pozitsiya (en passant va shax): 14 / 191 / 2812', () {
      final g = ChessGame('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1');
      expect(g.perft(1), 14);
      expect(g.perft(2), 191);
      expect(g.perft(3), 2812);
    });

    test('4-pozitsiya (aylanish va rokirovka): 6 / 264', () {
      final g = ChessGame(
          'r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1');
      expect(g.perft(1), 6);
      expect(g.perft(2), 264);
    });
  });

  test("Ahmoq mati: f3 e5 g4 Qh4#", () {
    final g = ChessGame();
    for (final m in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
      expect(g.playUci(m), isTrue, reason: m);
    }
    expect(g.result, ChessResult.checkmate);
    expect(g.san, ['f3', 'e5', 'g4', 'Qh4#']);
  });

  test('pat', () {
    final g = ChessGame('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
    expect(g.inCheck(), isFalse);
    expect(g.result, ChessResult.stalemate);
  });

  test("en passant: urilgan piyoda olib tashlanadi", () {
    final g = ChessGame();
    for (final m in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
      g.playUci(m);
    }
    expect(g.playUci('e5d6'), isTrue);
    expect(g.board[squareOf('d5')], '');
    expect(g.board[squareOf('d6')], 'P');
    expect(g.san.last, 'exd6');
    g.undo();
    expect(g.board[squareOf('d5')], 'p');
    expect(g.board[squareOf('e5')], 'P');
  });

  test("rokirovka: shax ostida va urilayotgan katakdan o'tib bo'lmaydi", () {
    final g = ChessGame('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    expect(g.playUci('e1g1'), isTrue);
    expect(g.board[squareOf('f1')], 'R');
    expect(g.san.last, 'O-O');

    // f1 ni qora fil uradi — qisqa rokirovka mumkin emas
    final h = ChessGame('4k3/8/8/8/8/8/6b1/R3K2R w KQ - 0 1');
    expect(h.playUci('e1g1'), isFalse);
    expect(h.playUci('e1c1'), isTrue);
  });

  test("rux qo'zg'alsa rokirovka huquqi yo'qoladi", () {
    final g = ChessGame('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    g.playUci('h1h2');
    g.playUci('a8a7');
    g.playUci('h2h1');
    g.playUci('a7a8');
    expect(g.playUci('e1g1'), isFalse);
    // h1 ruxi yurdi -> K yo'q, a8 ruxi yurdi -> q yo'q
    expect(g.castling, 'Qk');
  });

  test("piyoda aylanishi tanlanadi", () {
    final g = ChessGame('8/P7/8/8/8/8/8/k6K w - - 0 1');
    expect(g.playUci('a7a8n'), isTrue);
    expect(g.board[squareOf('a8')], 'N');
    expect(g.san.last, 'a8=N');
  });

  test('SAN: bir xil donalarni ajratish', () {
    // Ikkala rux d1 ga bora oladi -> fayl bilan ajratiladi
    final g = ChessGame('4k3/8/8/8/8/8/4K3/R6R w - - 0 1');
    g.playUci('a1d1');
    expect(g.san.last, 'Rad1');
    // Bir ustundagi ikki rux -> qator bilan ajratiladi
    final h = ChessGame('4k3/R7/8/8/8/8/4K3/R7 w - - 0 1');
    h.playUci('a1a4');
    expect(h.san.last, 'R1a4');
  });

  test('durang: uch marta takrorlanish', () {
    final g = ChessGame();
    for (var k = 0; k < 2; k++) {
      for (final m in ['g1f3', 'g8f6', 'f3g1', 'f6g8']) {
        g.playUci(m);
      }
    }
    expect(g.result, ChessResult.repetition);
  });

  test("durang: matga dona yetmaydi; 50 yurish", () {
    expect(ChessGame('8/8/8/4k3/8/8/2B5/4K3 w - - 0 1').result,
        ChessResult.material);
    expect(ChessGame('8/8/8/4k3/8/8/2R5/4K3 w - - 100 80').result,
        ChessResult.fiftyMoves);
  });

  test("yurishni qaytarish boshlang'ich holatga olib keladi", () {
    final g = ChessGame();
    final before = g.board.join();
    g.playUci('e2e4');
    g.playUci('e7e5');
    g.undo();
    g.undo();
    expect(g.board.join(), before);
    expect(g.turn, 'w');
    expect(g.san, isEmpty);
  });

  test('kompyuter: 1 yurishda matni topadi (qiyin va o\'rta)', () {
    for (final level in [2, 3]) {
      final g = ChessGame('6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1');
      final m = g.bestMove(level)!;
      g.play(m);
      expect(g.result, ChessResult.checkmate, reason: 'daraja $level: $m');
    }
  });

  test('kompyuter: himoyasiz farzinni oladi', () {
    final g = ChessGame('4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1');
    expect(g.bestMove(2).toString(), 'e4d5');
  });

  test("debyut kitobi: mashhur boshlanishlar taniladi", () {
    final g = ChessGame();
    expect(isBookPosition(g), isFalse); // hali yurilmagan
    g.playUci('e2e4');
    g.playUci('c7c5');
    expect(isBookPosition(g), isTrue);
    g.playUci('d1h5');
    expect(isBookPosition(g), isFalse);
  });

  group('yurish bahosi', () {
    MoveMark judge(List<String> moves, [String fen = ChessGame.startFen]) {
      final g = ChessGame(fen);
      for (final m in moves) {
        expect(g.playUci(m), isTrue, reason: m);
      }
      final before = g.board.join(',');
      final j = MoveJudge(g);
      MoveMark? mark;
      while (mark == null) {
        mark = j.work();
      }
      expect(g.board.join(','), before); // asl o'yin o'zgarmaydi
      expect(g.moveCount, moves.length);
      return mark;
    }

    test("har bir yurish baholanadi: 1 yurishda mat berish — ??, matni qo'yish — ★", () {
      const start = ['e2e4', 'e7e5', 'd1h5', 'b8c6', 'f1c4'];
      expect(judge([...start, 'g8f6']), MoveMark.blunder);
      expect(judge([...start, 'g7g6']), MoveMark.best);
      expect(judge([...start, 'g8f6', 'h5f7']), MoveMark.best);
      expect(judge([...start, 'g8f6', 'h5h3']), MoveMark.miss);
    });

    test("Opera partiyasi: mat oldidan farzin qurboni — !!", () {
      const moves =
          'e2e4 e7e5 g1f3 d7d6 d2d4 c8g4 d4e5 g4f3 d1f3 d6e5 f1c4 g8f6 f3b3 d8e7 b1c3 c7c6 '
          'c1g5 b7b5 c3b5 c6b5 c4b5 b8d7 e1c1 a8d8 d1d7 d8d7 h1d1 e7e6 b5d7 f6d7 b3b8';
      expect(judge(moves.split(' ')), MoveMark.brilliant);
    });

    test("himoyasiz farzinni olmaslik — xato, olish — ★", () {
      const fen = '4k3/8/8/3q4/4P3/8/8/4K3 w - - 0 1';
      expect(judge(['e4d5'], fen), MoveMark.best);
      expect(judge(['e1f1'], fen), MoveMark.blunder);
    });
  });

  testWidgets("stiker debyutdan keyin ham chiqadi, motda WINNER, keyin natija oynasi", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final g = ChessGame();
    for (final m in ['f2f3', 'e7e5']) {
      g.playUci(m);
    }
    await t.pumpWidget(MaterialApp(home: ChessScreen(initialGame: g)));
    Future<void> move(String from, String to) async {
      await t.tap(find.byKey(ValueKey('sq-$from')));
      await t.pump();
      await t.tap(find.byKey(ValueKey('sq-$to')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
    }

    await move('g2', 'g4');
    expect(find.text('??'), findsOneWidget);
    expect(find.byKey(const ValueKey('winner')), findsNothing);
    await move('d8', 'h4');
    expect(g.result, ChessResult.checkmate);
    expect(find.byKey(const ValueKey('winner')), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.text("Yana o'ynash"), findsNothing); // oyna taxtani darhol to'smaydi
    await t.pump(const Duration(seconds: 3));
    expect(find.text("Yana o'ynash"), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("rokirovka: shohni tanlab ruxni bossa ham bo'ladi, ikkala dona siljiydi, qaytadi", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final g = ChessGame('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    await t.pumpWidget(MaterialApp(home: ChessScreen(initialGame: g)));
    Finder at(String sq) => find.byKey(ValueKey('sq-$sq'));
    // Katak markaziga eng yaqin dona
    bool has(String piece, String sq) => t
        .widgetList<ChessPiece>(find.byType(ChessPiece))
        .where((w) => w.piece == piece && w.size > 30)
        .any((w) => (t.getCenter(find.byWidget(w)) - t.getCenter(at(sq))).distance < 4);

    expect(has('R', 'h1'), isTrue);
    await t.tap(at('e1'));
    await t.pump();
    await t.tap(at('h1'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 170));
    expect(has('R', 'f1'), isFalse); // hali yo'lda
    await t.pump(const Duration(milliseconds: 900));
    expect(g.san, ['O-O']);
    expect(has('K', 'g1'), isTrue);
    expect(has('R', 'f1'), isTrue);

    await t.tap(find.byTooltip('Yurishni qaytarish'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(has('K', 'e1'), isTrue);
    expect(has('R', 'h1'), isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("ekran: e2-e4, kompyuter javob beradi", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ChessScreen(vsAi: true, level: 1)));
    expect(find.text('Oq navbati'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('sq-e2')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('sq-e4')));
    await t.pump();
    expect(find.textContaining('1. e4'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(find.text('Oq navbati'), findsOneWidget); // kompyuter yurdi
  });
}
