import 'package:oyinim_server/oyinim_server.dart';
import 'package:test/test.dart';

const group = -100500;

/// Telegram o'rniga: chaqiruvlarni yozib boradi va guruhdagi xabarlarni eslab qoladi.
class FakeTelegram {
  final calls = <(String, Map<String, dynamic>)>[];

  /// message_id -> guruhda hozir ko'rinib turgan xabar.
  final visible = <int, Map<String, dynamic>>{};
  var botStatus = 'administrator';
  var _next = 1;

  Future<Map<String, dynamic>?> call(String method, Map<String, dynamic> body) async {
    calls.add((method, body));
    switch (method) {
      case 'getChatMember':
        return {'ok': true, 'result': {'status': botStatus}};
      case 'getChatAdministrators':
        return {
          'ok': true,
          'result': [
            {'user': {'id': 9, 'first_name': 'Bot', 'is_bot': true}},
            {'user': {'id': 3, 'first_name': 'Admin'}},
          ],
        };
      case 'sendMessage':
        visible[_next] = body;
        return {'ok': true, 'result': {'message_id': _next++}};
      case 'editMessageText':
        visible[body['message_id'] as int] = body;
      case 'deleteMessage':
        visible.remove(body['message_id']);
    }
    return {'ok': true, 'result': true};
  }

  String get text => visible.values.last['text'] as String;

  List<Map<String, dynamic>> get buttons {
    final markup = visible.values.last['reply_markup'] as Map?;
    return [
      for (final row in (markup?['inline_keyboard'] as List? ?? const [])) ...(row as List).cast<Map<String, dynamic>>(),
    ];
  }

  String get lastAnswer =>
      calls.lastWhere((c) => c.$1 == 'answerCallbackQuery').$2['text'] as String? ?? '';
}

Map<String, dynamic> user(int id) => {'id': id, 'first_name': 'U$id', 'username': 'user$id'};

Map<String, dynamic> msg(int from, String text, [Map<String, dynamic> extra = const {}]) => {
      'chat': {'id': group, 'type': 'supergroup', 'title': 'Guruh'},
      'from': user(from),
      'text': text,
      ...extra,
    };

void main() {
  late FakeTelegram tg;
  late Store db;
  late BreakBot bot;

  setUp(() {
    tg = FakeTelegram();
    db = Store();
    bot = BreakBot(api: tg.call, botId: 9, botUsername: 'BreakBot', db: db);
  });
  tearDown(() {
    bot.dispose();
    db.dispose();
  });

  Future<void> tap(int from, String label) async {
    final b = tg.buttons.firstWhere((b) => (b['text'] as String).contains(label));
    await bot.onCallback({
      'id': 'cq',
      'from': user(from),
      'data': b['callback_data'],
      'message': {'chat': {'id': group}},
    });
  }

  String roomCode() => (tg.buttons.first['url'] as String).split('play_').last;
  Object? play(String uid, String m, String code) =>
      playHandlers({})[m]!(Ctx(db, uid, 'N$uid'), {'code': code});
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  test("o'yin → raqib → ikkalasi kirishi bilan o'zi boshlanadi → natija guruhda", () async {
    expect(await bot.onGroupMessage(msg(2, 'salom')), isFalse); // yozgan odam eslab qolinadi
    expect(await bot.onGroupMessage(msg(1, '/break@BreakBot')), isTrue);
    expect(tg.text, contains("O'yinni tanlang"));

    await tap(2, 'Shaxmat'); // birovning chaqiruvini boshqa odam tanlay olmaydi
    expect(tg.text, contains("O'yinni tanlang"));
    await tap(1, 'Shaxmat');
    expect(tg.text, contains('raqibni tanlang'));
    final names = [for (final b in tg.buttons) b['text'] as String];
    expect(names, containsAll(['U2', 'Admin', '🙋 Kim xohlasa']));
    expect(names, isNot(contains('U1'))); // o'zi yo'q
    expect(names, isNot(contains('Bot')));

    await tap(1, 'U2');
    expect(tg.visible.length, 1); // tanlash xabari o'chgan, yangisi bildirishnoma bilan keldi
    expect(tg.text, contains('tg://user?id=2'));
    expect(tg.buttons.first['url'], startsWith('https://t.me/BreakBot?startapp=play_'));

    final code = roomCode();
    expect(() => play('tg7', 'play.join', code), throwsA(isA<GameError>())); // begona
    play('tg2', 'play.join', code);
    expect(db.get('play/$code')!['state'], 'lobby');
    play('tg1', 'play.join', code);
    expect(db.get('play/$code')!['state'], 'playing');
    await settle();
    expect(tg.text, contains("o'yin ketyapti"));

    play('tg1', 'play.leave', code);
    await settle();
    expect(tg.text, contains('U1 chiqib ketdi'));
    expect(tg.text, contains('<b>U2</b> yutdi'));
    expect(tg.buttons, isEmpty);
    expect(bot.active, 0);
  });

  test("«Kim xohlasa»: birinchi bosgan raqib bo'ladi, o'zi bosa olmaydi", () async {
    await bot.onGroupMessage(msg(1, '/break'));
    await tap(1, 'Shashka');
    await tap(1, 'Kim xohlasa');
    await tap(1, "Men o'ynayman");
    expect(tg.lastAnswer, contains("O'zingiz bilan"));
    await tap(5, "Men o'ynayman");
    expect(tg.text, contains('tg://user?id=5'));
    expect(db.get('play/${roomCode()}')!['game'], 'checkers');
  });

  test("xabariga javoban yoki @username bilan: raqib so'ralmaydi; rad etsa xona yopiladi", () async {
    await bot.onGroupMessage(msg(1, '/break', {
      'reply_to_message': {'from': user(4)},
    }));
    await tap(1, 'Shaxmat');
    final code = roomCode();
    expect(tg.text, contains('tg://user?id=4'));
    await tap(6, 'Rad etish'); // begona
    expect(db.exists('play/$code'), isTrue);
    await tap(4, 'Rad etish');
    expect(tg.text, contains('U4 rad etdi'));
    expect(db.exists('play/$code'), isFalse);

    await bot.onGroupMessage(msg(1, '/break @USER4'));
    await tap(1, 'Shaxmat');
    expect(tg.text, contains('tg://user?id=4'), reason: "@username tanildi");
  });

  test("bot admin bo'lmasa — admin qilishni so'raydi", () async {
    tg.botStatus = 'member';
    expect(await bot.onGroupMessage(msg(1, '/break')), isTrue);
    expect(tg.text, contains('admin'));
    expect(bot.active, 0);
    expect(await bot.onGroupMessage(msg(1, '/break@OtherBot')), isFalse);
    expect(await bot.onGroupMessage(msg(1, '/start_uno')), isFalse); // UNO ga o'tadi
  });

  test("vaqtida kirilmasa chaqiruv yopiladi", () async {
    bot.dispose();
    bot = BreakBot(api: tg.call, botId: 9, botUsername: 'BreakBot', db: db, ttl: const Duration(milliseconds: 50));
    await bot.onGroupMessage(msg(1, '/break'));
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(tg.text, contains('Vaqt tugadi'));
    expect(bot.active, 0);
  });

  test("kutayotgan odam ilovani yopsa, o'yin usiz boshlanib ketmaydi", () {
    final presence = PlayPresence(db);
    final code = createDuel(db, game: 'chess', players: {'tg1': 'A', 'tg2': 'B'});
    play('tg1', 'play.join', code);
    presence.update('tg1', false);
    play('tg2', 'play.join', code);
    expect(db.get('play/$code')!['state'], 'lobby');
    play('tg1', 'play.join', code); // qaytib kirdi
    expect(db.get('play/$code')!['state'], 'playing');
    presence.dispose();
  });
}
