import 'chess_game.dart';

/// Mashhur debyutlar (har biri — asosiy variantning birinchi yurishlari).
const _lines = [
  'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6', // Italyan partiyasi
  'e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3', // Ikki ot himoyasi
  'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1', // Ispan partiyasi
  'e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1', // Berlin himoyasi
  'e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6', // Shotland partiyasi
  'e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4', // Rus partiyasi
  'e2e4 e7e5 b1c3 g8f6', // Vena partiyasi
  'e2e4 e7e5 f2f4 e5f4 g1f3', // Shoh gambiti
  'e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6', // Sitsiliya: Naydorf
  'e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3', // Sitsiliya
  'e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4', // Sitsiliya: Taymanov
  'e2e4 c7c5 c2c3', // Alapin
  'e2e4 e7e6 d2d4 d7d5 b1c3 g8f6', // Fransuz himoyasi
  'e2e4 e7e6 d2d4 d7d5 e4e5 c7c5 c2c3', // Fransuz: oldinga surish
  'e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4', // Karo-Kann
  'e2e4 c7c6 d2d4 d7d5 e4e5 c8f5', // Karo-Kann: oldinga surish
  'e2e4 d7d5 e4d5 d8d5 b1c3 d5a5', // Skandinav himoyasi
  'e2e4 d7d6 d2d4 g8f6 b1c3 g7g6', // Pirts himoyasi
  'e2e4 g8f6 e4e5 f6d5 d2d4 d7d6', // Alyoxin himoyasi
  'd2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7', // Farzin gambiti
  'd2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3', // Slavyan himoyasi
  'd2d4 d7d5 c2c4 d5c4 g1f3', // Qabul qilingan farzin gambiti
  'd2d4 d7d5 c1f4 g8f6 e2e3', // London sistemasi
  'd2d4 d7d5 g1f3 g8f6 c1f4', // London sistemasi
  'd2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6', // Qadimgi hind himoyasi
  'd2d4 g8f6 c2c4 e7e6 b1c3 f8b4', // Nimsovich himoyasi
  'd2d4 g8f6 c2c4 e7e6 g1f3 b7b6', // Yangi hind himoyasi
  'd2d4 f7f5 g2g3 g8f6', // Golland himoyasi
  'c2c4 e7e5 b1c3 g8f6', // Ingliz debyuti
  'c2c4 c7c5 g1f3', // Ingliz debyuti: simmetrik
  'g1f3 d7d5 g2g3 g8f6 f1g2', // Reti debyuti
];

/// Hozirgi o'yin hali debyut kitobidan chiqmaganmi.
bool isBookPosition(ChessGame g) {
  if (!g.standardStart || g.moveCount == 0) return false;
  final played = g.uciMoves.join(' ');
  return _lines.any((l) => l == played || l.startsWith('$played '));
}
