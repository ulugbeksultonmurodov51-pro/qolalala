import 'dart:async';
import 'dart:math';

import 'play_online.dart';
import 'store.dart';
import 'uno/uno_bot.dart' show BotApi;

/// Xabar ostidagi tugmalar (qatorlar).
typedef _Keyboard = List<List<Map<String, dynamic>>>;

class _Person {
  final int id;
  final String name;
  final String? username;
  const _Person(this.id, this.name, [this.username]);

  String get uid => 'tg$id';
  String get mention => '<a href="tg://user?id=$id">${_esc(name)}</a>';
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// Guruhdagi bitta chaqiruv: o'yin va raqib tanlanadi, keyin o'yin xonasi ochiladi.
class _Duel {
  final int id;
  final int chatId;

  /// Guruh mavzusi (forum guruhlarda).
  final int? thread;
  final _Person owner;
  _Person? rival;
  String? game;

  /// «Kim xohlasa» tanlangan — birinchi bosgan odam raqib bo'ladi.
  bool open = false;

  int? message;

  /// O'yin xonasining kodi (raqib tanlangandan keyin).
  String? code;
  bool started = false;
  Timer? timer;

  /// Xabarni tahrirlashlar ketma-ket ketsin.
  Future<void> queue = Future.value();

  _Duel(this.id, this.chatId, this.thread, this.owner);
}

/// Guruhda `/break`: o'yin tanlanadi → raqib tanlanadi → ikkalasi tugmani bosib
/// Mini App'ga kiradi va o'yin o'zi boshlanadi.
///
/// Telegram botga guruh a'zolari ro'yxatini bermaydi, shuning uchun raqiblar — guruh
/// adminlari va bot admin bo'lganidan beri yozganlar. Boshqa odam uchun: uning xabariga
/// javoban /break yoziladi yoki «Kim xohlasa» tanlanadi.
class BreakBot {
  final BotApi api;
  final int botId;
  final String botUsername;
  final String appShortName;
  final Store db;

  /// Shu vaqt ichida o'yin boshlanmasa, chaqiruv yopiladi.
  final Duration ttl;

  static const games = {'chess': '♟ Shaxmat', 'checkers': '⚪ Shashka', 'snake': '🐍 Neon Snake'};
  static const _maxRivals = 8;

  final _duels = <int, _Duel>{};
  final _byCode = <String, _Duel>{};

  /// guruh -> yaqinda yozganlar (eng oxirgisi oxirida). Faqat xotirada turadi.
  final _seen = <int, Map<int, _Person>>{};
  int _nextId = Random().nextInt(1 << 20);

  BreakBot({
    required this.api,
    required this.botId,
    required this.botUsername,
    required this.db,
    this.appShortName = '',
    this.ttl = const Duration(minutes: 10),
  }) {
    db.addListener(_onDoc);
  }

  /// Testlar uchun: ochiq chaqiruvlar soni.
  int get active => _duels.length;

  static _Person? _person(Object? from) {
    if (from is! Map || from['is_bot'] == true || from['id'] is! int) return null;
    final name = [from['first_name'], from['last_name']].whereType<String>().join(' ').trim();
    final username = from['username'] as String?;
    return _Person(from['id'] as int, name.isEmpty ? (username ?? "O'yinchi") : name, username);
  }

  void _remember(int chatId, _Person p) {
    final people = _seen.putIfAbsent(chatId, () => {});
    people
      ..remove(p.id)
      ..[p.id] = p;
    if (people.length > 50) people.remove(people.keys.first);
  }

  // ---------------------------------------------------------------- xabarlar

  /// Guruhdagi xabar. `/break` bo'lsa — true.
  Future<bool> onGroupMessage(Map<String, dynamic> msg) async {
    final chatId = (msg['chat'] as Map)['id'] as int;
    final from = _person(msg['from']);
    if (from != null) _remember(chatId, from);
    if (msg['left_chat_member'] case final Map gone) _seen[chatId]?.remove(gone['id']);

    final words = (msg['text'] as String? ?? '').trim().split(RegExp(r'\s+'));
    final cmd = words.first.toLowerCase();
    if (cmd != '/break' && cmd != '/break@${botUsername.toLowerCase()}') return false;

    final thread = msg['is_topic_message'] == true ? msg['message_thread_id'] as int? : null;
    if (from == null) {
      await _send(chatId, thread, "Anonim holatda o'ynab bo'lmaydi. /break ni o'z nomingizdan yozing.");
      return true;
    }
    if (!await _botIsAdmin(chatId)) {
      await _send(chatId, thread,
          "🔑 /break ishlashi uchun avval meni guruhga <b>admin</b> qiling, keyin qayta yozing.");
      return true;
    }

    // Bir odamning guruhda bitta ochiq tanlovi bo'ladi
    for (final old in [..._duels.values]) {
      if (old.chatId == chatId && old.owner.id == from.id && old.code == null) {
        _forget(old);
        unawaited(_delete(old));
      }
    }

    final d = _Duel(_nextId++, chatId, thread, from)..rival = _mentioned(msg, words, chatId);
    if (d.rival?.id == from.id) d.rival = null;
    _duels[d.id] = d;
    d.timer = Timer(ttl, () => _expire(d));
    final vs = d.rival == null ? "o'ynamoqchi" : '${d.rival!.mention} bilan o\'ynamoqchi';
    final res = await _send(chatId, thread, "🎮 ${from.mention} $vs!\n\n<b>O'yinni tanlang:</b>", [
      [_button(games['chess']!, d, 'g', 'chess'), _button(games['checkers']!, d, 'g', 'checkers')],
      [_button(games['snake']!, d, 'g', 'snake')],
      [_button('✖️ Bekor qilish', d, 'x')],
    ]);
    d.message = _messageId(res);
    return true;
  }

  /// Buyruqda raqib ko'rsatilganmi: xabariga javob, @username yoki ism belgisi.
  _Person? _mentioned(Map<String, dynamic> msg, List<String> words, int chatId) {
    for (final e in (msg['entities'] as List? ?? const [])) {
      final p = e is Map && e['type'] == 'text_mention' ? _person(e['user']) : null;
      if (p != null) return p;
    }
    if (words.length > 1 && words[1].startsWith('@')) {
      final name = words[1].substring(1).toLowerCase();
      for (final p in _seen[chatId]?.values ?? const <_Person>[]) {
        if (p.username?.toLowerCase() == name) return p;
      }
    }
    // Mavzuli guruhda oddiy xabar ham mavzu ochilishiga "javob" bo'lib keladi
    final reply = msg['reply_to_message'];
    if (reply is! Map || reply['forum_topic_created'] != null) return null;
    return _person(reply['from']);
  }

  Future<bool> _botIsAdmin(int chatId) async {
    final res = await api('getChatMember', {'chat_id': chatId, 'user_id': botId});
    final status = (res?['result'] as Map?)?['status'];
    // Telegram javob bermasa — to'sib qo'ymaymiz
    return status == null || status == 'administrator' || status == 'creator';
  }

  // ---------------------------------------------------------------- tugmalar

  /// `brk:` bilan boshlanadigan tugma bosildi.
  Future<void> onCallback(Map<String, dynamic> cq) async {
    final id = cq['id'] as String;
    final user = _person(cq['from']);
    final parts = (cq['data'] as String? ?? '').split(':');
    final d = parts.length < 3 ? null : _duels[int.tryParse(parts[2])];
    final chatId = ((cq['message'] as Map?)?['chat'] as Map?)?['id'];
    if (user == null || d == null || d.chatId != chatId) {
      return _answer(id, 'Bu chaqiruv tugagan. Yangisi: /break');
    }
    _remember(d.chatId, user);
    final mine = user.id == d.owner.id;
    final arg = parts.length > 3 ? parts[3] : '';

    switch (parts[1]) {
      case 'x': // bekor qilish yoki rad etish
        if (!mine && user.id != d.rival?.id) return _answer(id, "Buni faqat o'yinchilar bosa oladi");
        if (d.started) return _answer(id, "O'yin allaqachon boshlangan");
        await _answer(id, '');
        return _cancel(d, mine ? '✖️ ${_esc(user.name)} chaqiruvni bekor qildi.' : '✖️ ${_esc(user.name)} rad etdi.');
      case 'g': // o'yin tanlandi
        if (!mine) return _answer(id, "Buni ${d.owner.name} tanlaydi. O'zingiz uchun: /break");
        if (d.game != null || !games.containsKey(arg)) return _answer(id, '');
        d.game = arg;
        await _answer(id, '');
        return d.rival != null ? _start(d) : _askRival(d);
      case 'p': // raqib tanlandi
        if (!mine) return _answer(id, 'Raqibni ${d.owner.name} tanlaydi');
        final rival = _seen[d.chatId]?[int.tryParse(arg)];
        if (d.game == null || d.rival != null || d.open || rival == null) return _answer(id, '');
        d.rival = rival;
        await _answer(id, '');
        return _start(d);
      case 'a': // kim xohlasa
        if (!mine) return _answer(id, 'Raqibni ${d.owner.name} tanlaydi');
        if (d.game == null || d.rival != null || d.open) return _answer(id, '');
        d.open = true;
        await _answer(id, '');
        return _edit(d, "${games[d.game]}\n\n${d.owner.mention} raqib kutyapti. <b>Kim o'ynaydi?</b>", [
          [_button("⚔️ Men o'ynayman", d, 't')],
          [_button('✖️ Bekor qilish', d, 'x')],
        ]);
      case 't': // chaqiruvni qabul qildi
        if (mine) return _answer(id, "O'zingiz bilan o'ynay olmaysiz 🙂");
        if (!d.open || d.rival != null) return _answer(id, 'Raqib topilgan');
        d.rival = user;
        await _answer(id, '');
        return _start(d);
    }
    return _answer(id, '');
  }

  Future<void> _askRival(_Duel d) async {
    final res = await api('getChatAdministrators', {'chat_id': d.chatId});
    final people = {...?_seen[d.chatId]};
    for (final m in (res?['result'] is List ? res!['result'] as List : const [])) {
      final p = m is Map ? _person(m['user']) : null;
      if (p == null || people.containsKey(p.id)) continue;
      // Yozmagan adminlar ro'yxat oxirida tursin
      _seen[d.chatId] = {p.id: p, ...?_seen[d.chatId]};
    }
    if (!_duels.containsKey(d.id)) return; // shu orada bekor qilingan
    final rivals = [
      for (final p in [...?_seen[d.chatId]?.values].reversed)
        if (p.id != d.owner.id) _button(_short(p.name), d, 'p', '${p.id}'),
    ].take(_maxRivals).toList();
    await _edit(
      d,
      "${games[d.game]}\n\n${d.owner.mention}, <b>raqibni tanlang:</b>\n"
      "<i>Ro'yxatda yo'qmi? Uning xabariga javoban /break yozing yoki «Kim xohlasa» ni bosing.</i>",
      [
        for (var k = 0; k < rivals.length; k += 2) rivals.sublist(k, min(k + 2, rivals.length)),
        [_button('🙋 Kim xohlasa', d, 'a')],
        [_button('✖️ Bekor qilish', d, 'x')],
      ],
    );
  }

  /// Raqib aniq: xona ochiladi va ikkalasi chaqiriladi.
  Future<void> _start(_Duel d) async {
    if (!_duels.containsKey(d.id)) return; // shu orada bekor qilingan
    final a = d.owner, b = d.rival!;
    final code = createDuel(db, game: d.game!, players: {a.uid: a.name, b.uid: b.name});
    d.code = code;
    _byCode[code] = d;
    d.timer?.cancel();
    d.timer = Timer(ttl, () => _expire(d));
    // Yangi xabar: tahrirda ismi belgilangan odamga bildirishnoma bormaydi
    final old = d.message;
    d.message = null;
    if (old != null) unawaited(api('deleteMessage', {'chat_id': d.chatId, 'message_id': old}));
    final res = await _send(
      d.chatId,
      d.thread,
      '${games[d.game]}\n\n⚔️ ${a.mention} — ${b.mention}\n\n'
      "Ikkalangiz ham tugmani bosing. Ikkalangiz kirishingiz bilan <b>o'yin o'zi boshlanadi</b>.",
      [
        [_enter("▶️ O'yinga kirish", code)],
        [_button('✖️ Rad etish', d, 'x')],
      ],
    );
    d.message = _messageId(res);
    // Xabar ketguncha o'yin boshlanib yoki chaqiruv yopilib ulgurgan bo'lishi mumkin
    if (!_duels.containsKey(d.id)) {
      await _delete(d);
    } else if (d.started) {
      await _showStarted(d);
    }
  }

  // ---------------------------------------------------------------- o'yin holati

  void _onDoc(String path, Map<String, dynamic>? doc) {
    if (_byCode.isEmpty || !path.startsWith('$kPlay/')) return;
    final d = _byCode[path.substring(kPlay.length + 1)];
    if (d == null) return;
    final state = doc?['state'];
    if (state == 'playing' && !d.started) {
      d.started = true;
      d.timer?.cancel();
      unawaited(_showStarted(d));
    } else if (doc == null || state == 'done') {
      _forget(d);
      final left = doc?['left'];
      final pair = '${games[d.game]}\n\n${_esc(d.owner.name)} — ${_esc(d.rival!.name)}\n\n';
      final gone = left == d.owner.uid ? d.owner : d.rival!;
      final won = left == d.owner.uid ? d.rival! : d.owner;
      unawaited(_edit(
        d,
        left is String
            ? '$pair🚪 ${_esc(gone.name)} chiqib ketdi. 🏆 <b>${_esc(won.name)}</b> yutdi!\n\nYangi o\'yin: /break'
            : "$pair🏁 O'yin tugadi.\n\nYangi o'yin: /break",
      ));
    }
  }

  Future<void> _showStarted(_Duel d) => _edit(
        d,
        '${games[d.game]}\n\n🔥 ${_esc(d.owner.name)} — ${_esc(d.rival!.name)}: <b>o\'yin ketyapti!</b>',
        [
          [_enter("↩️ O'yinga qaytish", d.code!)],
        ],
      );

  void _expire(_Duel d) {
    if (d.started) return;
    unawaited(_cancel(d, "⌛ Vaqt tugadi, o'yin boshlanmadi."));
  }

  Future<void> _cancel(_Duel d, String text) {
    _forget(d);
    final code = d.code;
    if (code != null) db.delete('$kPlay/$code');
    return _edit(d, '$text\n\nYangi o\'yin: /break');
  }

  void _forget(_Duel d) {
    d.timer?.cancel();
    _duels.remove(d.id);
    _byCode.remove(d.code);
  }

  // ---------------------------------------------------------------- yordamchilar

  static String _short(String s) => s.runes.length <= 24 ? s : '${String.fromCharCodes(s.runes.take(23))}…';

  Map<String, dynamic> _button(String text, _Duel d, String action, [String? arg]) =>
      {'text': text, 'callback_data': 'brk:$action:${d.id}${arg == null ? '' : ':$arg'}'};

  /// Guruhda Mini App faqat havola bilan ochiladi (web_app tugmasi shaxsiy chat uchun).
  Map<String, dynamic> _enter(String text, String code) => {
        'text': text,
        'url': 'https://t.me/$botUsername${appShortName.isEmpty ? '' : '/$appShortName'}?startapp=play_$code',
      };

  Future<Map<String, dynamic>?> _send(int chatId, int? thread, String text,
          [_Keyboard? keyboard]) =>
      api('sendMessage', {
        'chat_id': chatId,
        'message_thread_id': ?thread,
        'text': text,
        'parse_mode': 'HTML',
        'disable_web_page_preview': true,
        if (keyboard != null) 'reply_markup': {'inline_keyboard': keyboard},
      });

  Future<void> _edit(_Duel d, String text, [_Keyboard? keyboard]) {
    Future<void> run() async {
      final message = d.message;
      if (message == null) return;
      await api('editMessageText', {
        'chat_id': d.chatId,
        'message_id': message,
        'text': text,
        'parse_mode': 'HTML',
        'disable_web_page_preview': true,
        if (keyboard != null) 'reply_markup': {'inline_keyboard': keyboard},
      });
    }

    final done = d.queue.then((_) => run());
    d.queue = done;
    return done;
  }

  Future<void> _delete(_Duel d) async {
    if (d.message != null) {
      await api('deleteMessage', {'chat_id': d.chatId, 'message_id': d.message});
    }
  }

  Future<void> _answer(String callbackId, String text) async {
    await api('answerCallbackQuery', {
      'callback_query_id': callbackId,
      if (text.isNotEmpty) 'text': text,
    });
  }

  static int? _messageId(Map<String, dynamic>? res) =>
      ((res?['result'] as Map?)?['message_id'] as num?)?.toInt();

  void dispose() {
    for (final d in _duels.values) {
      d.timer?.cancel();
    }
  }
}
