import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oyinim/games/checkers/checkers_screen.dart';
import 'dart:async';

import 'package:oyinim/games/chess/chess_screen.dart';
import 'package:oyinim/games/snake/snake_screen.dart';
import 'package:oyinim/net/online_match.dart';
import 'package:oyinim/ui/kit.dart';
import 'package:oyinim/ui/online_away.dart';

/// Server o'rniga: yuborilgan yurishlar ro'yxatga tushadi.
class FakeMatch {
  final moves = ValueNotifier<List<String>>(const []);
  final left = ValueNotifier<String?>(null);
  final sent = <String>[];
  var ended = false;
  final undoBy = ValueNotifier<String?>(null);
  final answers = <bool>[];

  OnlineMatch build({required bool iAmFirst}) => OnlineMatch(
        code: 'ABC123',
        myUid: 'me',
        players: const [('me', 'Men'), ('foe', 'Ali')],
        first: iAmFirst ? 'me' : 'foe',
        seed: 1,
        countdown: 0,
        moves: moves,
        left: left,
        send: (m) {
          sent.add(m);
          moves.value = [...moves.value, m]; // server aks-sadosi
        },
        end: () => ended = true,
        again: () {},
        undoBy: undoBy,
        askUndo: () => undoBy.value = 'me',
        cancelUndo: () => undoBy.value = null,
        answerUndo: answers.add,
      );
}

int sq(int r, int c) => r * 8 + c;

void main() {
  setUp(() {});

  testWidgets("shaxmat onlayn: oq yuradi, yurish yuboriladi, raqib javobi taxtaga tushadi", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final f = FakeMatch();
    await t.pumpWidget(MaterialApp(home: ChessScreen(online: f.build(iAmFirst: true))));
    await t.pump();
    expect(find.text('Sizning navbatingiz'), findsOneWidget);
    expect(find.text('Men (siz)'), findsOneWidget);
    expect(find.text('Ali'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('sq-e2')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('sq-e4')));
    await t.pump();
    expect(f.sent, ['e2e4']);
    expect(find.text('Raqib navbati'), findsOneWidget);
    expect(find.byType(ThinkingHint), findsOneWidget); // raqib panelida qum soat

    // Raqib navbatida bosish hech narsa qilmaydi
    await t.tap(find.byKey(const ValueKey('sq-d2')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('sq-d4')));
    await t.pump();
    expect(f.sent, ['e2e4']);

    f.moves.value = ['e2e4', 'e7e5'];
    await t.pump();
    expect(find.text('Sizning navbatingiz'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("shaxmat onlayn: qaytarish — raqib rozi bo'lsa yurish ortga, bo'lmasa joyida", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final f = FakeMatch();
    await t.pumpWidget(MaterialApp(home: ChessScreen(online: f.build(iAmFirst: true))));
    await t.pump();
    final button = find.byKey(const ValueKey('online-undo'));
    expect(t.widget<IconButton>(button).onPressed, isNull); // hali yurilmagan

    f.moves.value = ['e2e4', 'e7e5'];
    await t.pump();
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Ali javobini kutyapmiz'), findsOneWidget);

    // Rad etdi: taxta o'zgarmaydi
    f.undoBy.value = null;
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text("Ali rozi bo'lmadi"), findsOneWidget);
    expect(find.textContaining('1. e4 e5'), findsOneWidget);

    // Rozi bo'ldi: ikkala yurish ham qaytadi, yana mening navbatim
    f.undoBy.value = 'me';
    await t.pump();
    f.moves.value = const [];
    f.undoBy.value = null;
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('1. e4'), findsNothing);
    expect(find.text('Sizning navbatingiz'), findsOneWidget);

    // Qaytgandan keyin boshqacha yurish mumkin
    await t.tap(find.byKey(const ValueKey('sq-d2')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('sq-d4')));
    await t.pump();
    expect(f.sent, ['d2d4']);
    expect(find.textContaining('1. d4'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("onlayn: raqib qaytarishni so'raydi — Roziman / Yo'q", (t) async {
    t.view.physicalSize = const Size(320 * 2, 568 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    for (final chess in [true, false]) {
      final f = FakeMatch();
      final match = f.build(iAmFirst: false);
      await t.pumpWidget(MaterialApp(
        key: ValueKey(chess),
        home: chess ? ChessScreen(online: match) : CheckersScreen(online: match),
      ));
      await t.pump();
      f.moves.value = [chess ? 'e2e4' : '${sq(5, 2)}-${sq(4, 3)}'];
      await t.pump(const Duration(milliseconds: 800));
      f.undoBy.value = 'foe';
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Ali yurishini qaytarmoqchi'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const ValueKey('undo-yes')));
      expect(f.answers, [true]);
      f.moves.value = const [];
      f.undoBy.value = null;
      await t.pump(const Duration(milliseconds: 800));
      expect(find.textContaining("o'ylayapti"), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets("shaxmat onlayn: qora o'yinchi oq yurishini kutadi; raqib chiqsa — yutdingiz", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final f = FakeMatch();
    await t.pumpWidget(MaterialApp(home: ChessScreen(online: f.build(iAmFirst: false))));
    await t.pump();
    expect(find.text('Raqib navbati'), findsOneWidget);
    f.moves.value = ['d2d4'];
    await t.pump();
    expect(find.text('Sizning navbatingiz'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('sq-d7')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('sq-d5')));
    await t.pump();
    expect(f.sent, ['d7d5']);
    f.left.value = 'foe';
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Raqib chiqib ketdi'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("raqib uzilsa: ismi va qolgan vaqt ko'rinadi", (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: OnlineAwayBanner(name: 'Ali'))));
    expect(find.text("Ali o'yindan chiqdi"), findsOneWidget);
    expect(find.text('15 s kutamiz'), findsOneWidget);
    await t.pump();
    await t.pump(const Duration(milliseconds: 5500));
    expect(find.text('10 s kutamiz'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("shashka onlayn: qora o'yinchi — raqib yurishi qo'llanadi, o'z yurishi yuboriladi", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final f = FakeMatch();
    await t.pumpWidget(MaterialApp(home: CheckersScreen(online: f.build(iAmFirst: false))));
    await t.pump();
    expect(find.text('Ali navbati'), findsOneWidget);
    f.moves.value = ['${sq(5, 2)}-${sq(4, 3)}'];
    await t.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('Sizning navbatingiz'), findsOneWidget);
    await t.tap(find.byKey(ValueKey('sq-${sq(2, 5)}')));
    await t.pump();
    await t.tap(find.byKey(ValueKey('sq-${sq(3, 4)}')));
    await t.pump(const Duration(milliseconds: 100));
    expect(f.sent, ['${sq(2, 5)}-${sq(3, 4)}']);
    expect(find.text('Ali navbati'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("neon snake onlayn: holat yuboriladi, raqib ilonchasi paydo bo'ladi, raund vaqti", (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final sent = <Map<String, dynamic>>[];
    final foe = StreamController<Map<String, dynamic>?>();
    final match = OnlineMatch(
      code: 'ABC123',
      myUid: 'me',
      players: const [('me', 'Men'), ('foe', 'Ali')],
      first: 'me',
      seed: 5,
      countdown: 0,
      moves: ValueNotifier(const []),
      left: ValueNotifier(null),
      send: (_) {},
      end: () {},
      again: () {},
      sendState: sent.add,
      watchState: (uid) => foe.stream,
    );
    await t.pumpWidget(MaterialApp(home: SnakeScreen(online: match)));
    for (var k = 0; k < 6; k++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(sent, isNotEmpty);
    expect(sent.last['v'], isTrue);
    expect(find.byKey(const ValueKey('round-time')), findsOneWidget);
    foe.add({'x': 100.0, 'y': 0.0, 'a': 0.0, 'l': 20, 'v': true, 'n': 0, 'b': 20, 'e': <String>[]});
    await t.pump(const Duration(milliseconds: 60));
    expect(find.text('Ali'), findsWidgets); // reytingda
    await t.pumpWidget(const SizedBox());
    unawaited(foe.close());
  });
}
