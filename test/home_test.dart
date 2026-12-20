import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oyinim/screens/home_screen.dart';

void main() {
  testWidgets("bosh ekran: 8 ta o'yin kartochkasi, kichik ekranda ham sig'adi", (t) async {
    for (final size in const [Size(360, 640), Size(412, 915)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(const MaterialApp(home: HomeScreen()));
      await t.pump(const Duration(milliseconds: 1200));
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('game-Ilon va narvon')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
    t.view.reset();
  });

  testWidgets("Shaxmat va Shashka tepada yonma-yon, qolganlari pastda", (t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: HomeScreen(allGames: false)));
    await t.pump(const Duration(milliseconds: 1200));
    final chess = t.getRect(find.byKey(const ValueKey('game-Shaxmat')));
    final checkers = t.getRect(find.byKey(const ValueKey('game-Shashka')));
    final stack = t.getRect(find.byKey(const ValueKey('game-Stack')));
    expect(chess.top, checkers.top);
    expect(chess.size, checkers.size);
    expect(chess.right, lessThan(checkers.left));
    expect(find.text("Boshqa o'yinlar"), findsOneWidget);
    expect(stack.top, greaterThan(chess.bottom));
    expect(stack.width, lessThan(chess.width * 0.75)); // qolganlari kichikroq
    expect(stack.height, lessThan(chess.height * 0.75));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets("oddiy foydalanuvchiga 4 ta o'yin, adminga hammasi; murojaat tugmasi", (t) async {
    await t.pumpWidget(const MaterialApp(home: HomeScreen(allGames: false)));
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.byKey(const ValueKey('game-Stack')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-Shaxmat')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-Ilon va narvon')), findsNothing);
    expect(find.text('Murojaat: @Ulugbeck_dev'), findsOneWidget);
    await t.pumpWidget(const MaterialApp(home: HomeScreen(allGames: true)));
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.byKey(const ValueKey('game-Ilon va narvon')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
