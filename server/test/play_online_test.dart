import 'package:oyinim_server/oyinim_server.dart';
import 'package:test/test.dart';

void main() {
  final h = playHandlers({'111'});
  Object? call(Store db, String uid, String m, [Map<String, dynamic> p = const {}]) =>
      h[m]!(Ctx(db, uid, 'N$uid'), p);

  test("shaxmat xonasi: istalgan foydalanuvchi ochadi, navbat tekshiriladi, ranglar almashadi", () {
    final db = Store();
    // Istalgan foydalanuvchi xona ocha oladi
    expect((call(db, 'tg2', 'play.create', {'game': 'chess'}) as Map)['code'], isA<String>());
    expect(() => call(db, 'tg2', 'play.create', {'game': 'tetris'}), throwsA(isA<GameError>()));
    final code = (call(db, 'tg111', 'play.create', {'game': 'chess'}) as Map)['code'] as String;
    call(db, 'tg2', 'play.join', {'code': code});
    expect(() => call(db, 'tg3', 'play.join', {'code': code}), throwsA(isA<GameError>())); // 2 kishilik
    call(db, 'tg111', 'play.ready', {'code': code, 'ready': true});
    call(db, 'tg2', 'play.ready', {'code': code, 'ready': true});
    var d = db.get('play/$code')!;
    expect(d['state'], 'playing');
    expect(d['first'], 'tg111');

    expect(() => call(db, 'tg2', 'play.move', {'code': code, 'm': 'e7e5'}), throwsA(isA<GameError>()));
    call(db, 'tg111', 'play.move', {'code': code, 'm': 'e2e4'});
    expect(() => call(db, 'tg111', 'play.move', {'code': code, 'm': 'd2d4'}), throwsA(isA<GameError>()));
    call(db, 'tg2', 'play.move', {'code': code, 'm': 'e7e5'});
    expect(db.get('play/$code')!['moves'], ['e2e4', 'e7e5']);

    call(db, 'tg2', 'play.end', {'code': code});
    call(db, 'tg2', 'play.again', {'code': code});
    call(db, 'tg111', 'play.ready', {'code': code, 'ready': true});
    call(db, 'tg2', 'play.ready', {'code': code, 'ready': true});
    d = db.get('play/$code')!;
    expect(d['first'], 'tg2'); // 2-raundda ikkinchi o'yinchi oq
    expect(d['moves'], isEmpty);
    db.dispose();
  });

  test("yurishni qaytarish: faqat raqib rozi bo'lsa", () {
    final db = Store();
    final code = (call(db, 'tg1', 'play.create', {'game': 'chess'}) as Map)['code'] as String;
    final p = {'code': code};
    call(db, 'tg2', 'play.join', p);
    for (final u in ['tg1', 'tg2']) {
      call(db, u, 'play.ready', {...p, 'ready': true});
    }
    Map<String, dynamic> room() => db.get('play/$code')!;

    expect(() => call(db, 'tg1', 'play.undoAsk', p), throwsA(isA<GameError>())); // yurish yo'q
    call(db, 'tg1', 'play.move', {...p, 'm': 'e2e4', 'n': 0});
    expect(() => call(db, 'tg2', 'play.undoAsk', p), throwsA(isA<GameError>())); // o'zi yurmagan

    // Raqib hali yurmagan: 1 ta yurish qaytadi
    call(db, 'tg1', 'play.undoAsk', p);
    expect(room()['undoBy'], 'tg1');
    expect(() => call(db, 'tg1', 'play.undoAnswer', {...p, 'ok': true}), throwsA(isA<GameError>()));
    call(db, 'tg2', 'play.undoAnswer', {...p, 'ok': true});
    expect(room()['moves'], isEmpty);
    expect(room()['undoBy'], isNull);

    // Raqib javob yurgan: ikkalasi qaytadi. Rad etilsa — keyingi yurishgacha qayta so'ralmaydi
    call(db, 'tg1', 'play.move', {...p, 'm': 'd2d4', 'n': 0});
    call(db, 'tg2', 'play.move', {...p, 'm': 'd7d5', 'n': 1});
    call(db, 'tg1', 'play.undoAsk', p);
    call(db, 'tg2', 'play.undoAnswer', {...p, 'ok': false});
    expect(room()['moves'], ['d2d4', 'd7d5']);
    expect(() => call(db, 'tg1', 'play.undoAsk', p), throwsA(isA<GameError>()));
    call(db, 'tg1', 'play.move', {...p, 'm': 'c2c4', 'n': 2});
    call(db, 'tg2', 'play.move', {...p, 'm': 'e7e6', 'n': 3});
    call(db, 'tg1', 'play.undoAsk', p);
    call(db, 'tg2', 'play.undoAnswer', {...p, 'ok': true});
    expect(room()['moves'], ['d2d4', 'd7d5']);

    // Eski holat uchun yuborilgan yurish qabul qilinmaydi
    expect(() => call(db, 'tg1', 'play.move', {...p, 'm': 'b1c3', 'n': 4}), throwsA(isA<GameError>()));

    // Yurish so'rovni bekor qiladi, kechikkan javob hech narsa qilmaydi
    call(db, 'tg1', 'play.undoAsk', p);
    call(db, 'tg1', 'play.move', {...p, 'm': 'c2c4', 'n': 2});
    expect(room()['undoBy'], isNull);
    call(db, 'tg2', 'play.undoAnswer', {...p, 'ok': true});
    expect(room()['moves'], ['d2d4', 'd7d5', 'c2c4']);
    db.dispose();
  });

  test("ilova yopilsa: raqib darhol biladi, qaytsa davom etadi, qaytmasa raqib yutadi", () async {
    final db = Store();
    final presence = PlayPresence(db, wait: const Duration(milliseconds: 60));
    final code = (call(db, 'tg1', 'play.create', {'game': 'chess'}) as Map)['code'] as String;
    call(db, 'tg2', 'play.join', {'code': code});
    Map<String, dynamic> room() => db.get('play/$code')!;

    presence.update('tg2', false); // kutish xonasida — xona buzilmaydi
    expect(room()['away'], isNull);
    for (final u in ['tg1', 'tg2']) {
      call(db, u, 'play.ready', {'code': code, 'ready': true});
    }

    presence.update('tg2', false);
    expect(room()['away'], ['tg2']);
    expect(room()['state'], 'playing');
    presence.update('tg2', true); // qaytdi
    expect(room()['away'], isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(room()['state'], 'playing');

    presence.update('tg2', false);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(room()['state'], 'done');
    expect(room()['left'], 'tg2');
    expect((room()['players'] as Map).keys, ['tg1']);
    presence.dispose();
    db.dispose();
  });

  test("o'yin paytida chiqib ketsa — tugaydi; snake holati alohida hujjatda", () {
    final db = Store();
    final code = (call(db, 'tg111', 'play.create', {'game': 'snake'}) as Map)['code'] as String;
    for (final u in ['tg2', 'tg3']) {
      call(db, u, 'play.join', {'code': code});
    }
    for (final u in ['tg111', 'tg2', 'tg3']) {
      call(db, u, 'play.ready', {'code': code, 'ready': true});
    }
    expect(db.get('play/$code')!['state'], 'playing');
    call(db, 'tg2', 'play.state', {'code': code, 's': {'x': 1}});
    expect(db.get('pst/$code/tg2'), {'x': 1});
    call(db, 'tg2', 'play.leave', {'code': code});
    expect(db.get('pst/$code/tg2'), isNull);
    expect(db.get('play/$code')!['state'], 'playing'); // 2 kishi qoldi — davom etadi
    call(db, 'tg3', 'play.leave', {'code': code});
    expect(db.get('play/$code')!['state'], 'done');
    db.dispose();
  });
}
