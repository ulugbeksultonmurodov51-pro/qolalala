import 'dart:async';
import 'dart:math';

import 'context.dart';
import 'store.dart';

const kPlay = 'play';

/// Jonli o'yinlarda har bir o'yinchining tez yangilanadigan holati.
const kPlayState = 'pst';

/// Onlayn o'yinlar va ulardagi o'yinchilar soni.
const kPlayGames = {'chess': 2, 'checkers': 2, 'snake': 4};

/// Navbatma-navbat o'ynaladigan o'yinlar (yurishlar ketma-ketligi tekshiriladi).
const kTurnGames = {'chess', 'checkers'};

/// Onlayn xonalar (Shaxmat, Shashka, Neon Snake).
///
/// Xonani istalgan foydalanuvchi ochadi va do'stlarini havola bilan taklif qiladi.
/// Hujjat `play/<KOD>`:
///   game, host, state: lobby | playing | done, round, first (birinchi yuruvchi),
///   players: {uid: {name, order, ready}}, moves: [yurish matni, ...],
///   startAt, serverNow, left (chiqib ketgan o'yinchi),
///   undoBy (yurishni qaytarishni so'ragan o'yinchi), undoNo (rad etilgan payt),
///   only: {uid: ism} — guruhdagi /break xonasi: faqat shu ikki kishi kiradi va 1-raund
///   ikkalasi kirishi bilan o'zi boshlanadi ([createDuel]),
///   away: [uid, ...] — o'yin paytida aloqasi uzilganlar ([PlayPresence])
///
/// Navbatli o'yinlarda server faqat navbat tartibini tekshiradi va yurishni
/// tarqatadi — qoidalarni har bir telefon o'zi tekshiradi (bir xil mantiq).
/// Jonli o'yinda (snake) har bir o'yinchi holatini `pst/<KOD>/<uid>` ga yozadi.
Map<String, Handler> playHandlers(Set<String> adminIds) => {
      'play.create': (c, p) => _create(c, p, adminIds),
      'play.join': _join,
      'play.ready': _ready,
      'play.move': _move,
      'play.undoAsk': _undoAsk,
      'play.undoCancel': _undoCancel,
      'play.undoAnswer': _undoAnswer,
      'play.state': _state,
      'play.end': _end,
      'play.again': _again,
      'play.leave': _leave,
    };

final _rnd = Random();

Object? _create(Ctx c, Map<String, dynamic> p, Set<String> adminIds) {
  final game = pStr(p, 'game', maxLen: 20);
  if (!kPlayGames.containsKey(game)) throw GameError("Noma'lum o'yin");
  final code = c.db.newCode(kPlay);
  c.db.set('$kPlay/$code', {
    'code': code,
    'game': game,
    'host': c.uid,
    'state': 'lobby',
    'round': 1,
    'players': {
      c.uid: {'name': c.name, 'order': 0, 'ready': false},
    },
    'moves': <String>[],
  });
  return {'code': code};
}

/// Guruhda /break bilan tanlangan ikki kishi uchun xona. Kodini qaytaradi.
String createDuel(Store db, {required String game, required Map<String, String> players}) {
  final code = db.newCode(kPlay);
  db.set('$kPlay/$code', {
    'code': code,
    'game': game,
    'host': players.keys.first,
    'state': 'lobby',
    'round': 1,
    'only': players,
    'players': <String, dynamic>{},
    'moves': <String>[],
  });
  return code;
}

Map<String, dynamic> _room(Ctx c, Map<String, dynamic> p) =>
    c.db.require('$kPlay/${pCode(p)}', 'Xona topilmadi yoki yopilgan');

Map<String, dynamic> _players(Map<String, dynamic> d) => d['players'] as Map<String, dynamic>;

void _save(Ctx c, Map<String, dynamic> d) => c.db.set('$kPlay/${d['code']}', d);

void _requireMember(Ctx c, Map<String, dynamic> d) {
  if (!_players(d).containsKey(c.uid)) throw GameError('Siz bu xonada emassiz');
}

/// O'yinchilar kirgan tartibida.
List<String> _order(Map<String, dynamic> d) {
  final players = _players(d);
  return players.keys.toList()
    ..sort((a, b) => (players[a]['order'] as int).compareTo(players[b]['order'] as int));
}

Object? _join(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  final players = _players(d);
  if (players.containsKey(c.uid)) {
    (players[c.uid] as Map)['name'] = c.name;
  } else {
    final only = d['only'] as Map?;
    if (only != null && !only.containsKey(c.uid)) {
      throw GameError("Bu o'yin ${only.values.join(' va ')} uchun. O'zingiz o'ynash uchun guruhda /break yozing");
    }
    if (d['state'] != 'lobby') throw GameError("O'yin allaqachon boshlangan");
    final max = only?.length ?? kPlayGames[d['game']] ?? 2;
    if (players.length >= max) throw GameError("Xonada joy yo'q ($max kishi)");
    final order = players.values.fold<int>(0, (m, e) => max2(m, (e['order'] as int) + 1));
    players[c.uid] = {'name': c.name, 'order': order, 'ready': false};
    if (only != null && d['round'] == 1 && players.length == only.length) _begin(d);
  }
  _save(c, d);
  return {'code': d['code'], 'game': d['game']};
}

int max2(int a, int b) => a > b ? a : b;

Object? _ready(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (d['state'] != 'lobby') return null;
  (_players(d)[c.uid] as Map)['ready'] = p['ready'] == true;
  final players = _players(d).values.cast<Map>();
  if (players.length >= 2 && players.every((e) => e['ready'] == true)) _begin(d);
  _save(c, d);
  return null;
}

/// Raundni boshlaydi.
void _begin(Map<String, dynamic> d) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final order = _order(d);
  d['state'] = 'playing';
  d['moves'] = <String>[];
  d['left'] = null;
  d['away'] = <String>[];
  d['undoBy'] = null;
  d['undoNo'] = null;
  d['serverNow'] = now;
  d['startAt'] = now + 3000;
  d['seed'] = _rnd.nextInt(1 << 30);
  // Navbatli o'yinda birinchi yuruvchi har raundda almashadi
  d['first'] = order[((d['round'] as int) - 1) % order.length];
}

Object? _move(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (d['state'] != 'playing') throw GameError("O'yin hozir bormayapti");
  final m = pStr(p, 'm', maxLen: 200);
  final moves = (d['moves'] as List).cast<String>();
  // Yurish boshqa holat uchun qilingan (shu orada yurish qaytarilgan)
  final n = p['n'];
  if (n is int && n != moves.length) throw GameError("Taxta o'zgardi, qaytadan yuring");
  if (kTurnGames.contains(d['game'])) {
    // Navbat: juft yurishlar — birinchi yuruvchi, toq — ikkinchisi
    final first = d['first'] as String;
    final mine = (moves.length.isEven) == (c.uid == first);
    if (!mine) throw GameError('Hozir sizning navbatingiz emas');
  }
  if (moves.length >= 2000) throw GameError("Yurishlar juda ko'p");
  d['moves'] = [...moves, m];
  // Yurish qilindi — javobsiz qaytarish so'rovi bekor bo'ladi
  d['undoBy'] = null;
  d['undoNo'] = null;
  _save(c, d);
  return {'n': moves.length + 1};
}

/// [uid] so'rasa nechta yurish qaytadi: raqib hali yurmagan bo'lsa 1 ta,
/// raqib javob yurishini qilgan bo'lsa 2 ta (u ham qaytadi). 0 — qaytaradigan yurish yo'q.
int _undoCount(Map<String, dynamic> d, String uid) {
  final n = (d['moves'] as List).length;
  final myTurn = n.isEven == (uid == d['first']);
  final count = myTurn ? 2 : 1;
  return n >= count ? count : 0;
}

/// Yurishni qaytarishni so'rash. Raqib rozi bo'lsagina qaytadi.
Object? _undoAsk(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (!kTurnGames.contains(d['game'])) throw GameError("Bu o'yinda yurish qaytarilmaydi");
  if (d['state'] != 'playing') throw GameError("O'yin hozir bormayapti");
  if (d['undoBy'] == c.uid) return null;
  if (d['undoBy'] != null) throw GameError("Avval raqib so'roviga javob bering");
  if (_undoCount(d, c.uid) == 0) throw GameError("Qaytaradigan yurishingiz yo'q");
  // Rad etilgan bo'lsa — keyingi yurishgacha qayta so'rab bo'lmaydi
  if (d['undoNo'] == c.uid) throw GameError("Raqib rozi bo'lmadi. Keyingi yurishdan so'ng so'rang");
  d['undoBy'] = c.uid;
  _save(c, d);
  return null;
}

Object? _undoCancel(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (d['undoBy'] != c.uid) return null;
  d['undoBy'] = null;
  _save(c, d);
  return null;
}

/// Raqibning javobi: {ok: true} — rozi, yurish(lar) qaytadi.
Object? _undoAnswer(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  final by = d['undoBy'];
  if (by == null || d['state'] != 'playing') return null; // so'rov allaqachon bekor bo'lgan
  if (by == c.uid) throw GameError("O'z so'rovingizga javob bera olmaysiz");
  if (p['ok'] == true) {
    final moves = (d['moves'] as List).cast<String>();
    d['moves'] = moves.sublist(0, moves.length - _undoCount(d, by as String));
    d['undoNo'] = null;
  } else {
    d['undoNo'] = by;
  }
  d['undoBy'] = null;
  _save(c, d);
  return null;
}

/// Jonli o'yin holati (snake): faqat shu o'yinchining holat hujjati yangilanadi.
Object? _state(Ctx c, Map<String, dynamic> p) {
  final code = pCode(p);
  final s = p['s'];
  if (s is! Map) throw GameError("Noto'g'ri holat");
  c.db.set('$kPlayState/$code/${c.uid}', Map<String, dynamic>.from(s));
  return null;
}

Object? _end(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (d['state'] == 'playing') {
    d['state'] = 'done';
    d['undoBy'] = null;
    _save(c, d);
  }
  return null;
}

Object? _again(Ctx c, Map<String, dynamic> p) {
  final d = _room(c, p);
  _requireMember(c, d);
  if (d['state'] == 'done') {
    d['state'] = 'lobby';
    d['round'] = (d['round'] as int) + 1;
    d['moves'] = <String>[];
    d['left'] = null;
    for (final e in _players(d).values.cast<Map>()) {
      e['ready'] = false;
    }
    _save(c, d);
  }
  return null;
}

Object? _leave(Ctx c, Map<String, dynamic> p) {
  final code = pCode(p);
  final path = '$kPlay/$code';
  c.db.delete('$kPlayState/$code/${c.uid}');
  final d = c.db.get(path);
  if (d != null) _drop(c.db, path, d, c.uid);
  return null;
}

/// O'yinchini xonadan chiqaradi.
void _drop(Store db, String path, Map<String, dynamic> d, String uid) {
  final players = _players(d);
  if (players.remove(uid) == null) return;
  if (players.isEmpty) {
    // Guruh xonasi raqib kirguncha ochiq turadi: havola bilan qayta kirsa bo'ladi
    if (d['only'] != null && d['state'] == 'lobby') {
      db.set(path, d);
    } else {
      db.delete(path);
    }
    return;
  }
  if (d['host'] == uid) d['host'] = players.keys.first;
  d['away'] = _away(d)..remove(uid);
  // O'yin paytida chiqsa: navbatli o'yinda raqib yutadi
  if (d['state'] == 'playing') {
    d['left'] = uid;
    d['undoBy'] = null;
    if (kTurnGames.contains(d['game']) || players.length < 2) d['state'] = 'done';
  }
  db.set(path, d);
}

List<String> _away(Map<String, dynamic> d) => [...(d['away'] as List? ?? const []).cast<String>()];

/// Uzilgan o'yinchini kutish vaqti (ilovadagi `kAwaySeconds` bilan bir xil).
const kAwayWait = Duration(seconds: 15);

/// O'yin paytida ilovani yopgan yoki aloqasi uzilgan o'yinchilar.
///
/// Uzilishi bilan `away` ga yoziladi — raqib darhol xabar topadi. [wait] ichida
/// qaytmasa, "chiqish" bosgandek xonadan chiqariladi va raqib yutadi.
class PlayPresence {
  final Store db;
  final Duration wait;
  final _timers = <String, Timer>{};

  PlayPresence(this.db, {this.wait = kAwayWait});

  void update(String uid, bool online) {
    for (final path in db.pathsIn(kPlay)) {
      final d = db.get(path)!;
      if (!_players(d).containsKey(uid)) continue;
      final key = '$path $uid';
      final away = _away(d);
      _timers.remove(key)?.cancel();
      if (online) {
        if (away.remove(uid)) db.set(path, d..['away'] = away);
      } else if (d['state'] == 'lobby' && d['only'] != null) {
        // Ilovani yopgan odamni "kirgan" deb hisoblab, o'yinni usiz boshlab yubormaymiz
        _drop(db, path, d, uid);
      } else if (d['state'] == 'playing') {
        if (!away.contains(uid)) db.set(path, d..['away'] = [...away, uid]);
        _timers[key] = Timer(wait, () {
          _timers.remove(key);
          final now = db.get(path);
          if (now == null || now['state'] != 'playing' || !_away(now).contains(uid)) return;
          db.delete('$kPlayState/${now['code']}/$uid');
          _drop(db, path, now, uid);
        });
      }
    }
  }

  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }
}
