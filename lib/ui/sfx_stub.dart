/// Tovush yo'q muhit (Android, testlar).
class Sfx {
  Sfx._();

  /// Tovush chalish mumkinmi (tugmani ko'rsatish uchun).
  static bool get available => false;
  static bool get muted => true;
  static set muted(bool value) {}

  static void play(String name, {double delay = 0}) {}
}
