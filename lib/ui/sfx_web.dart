import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Vebda: web/sfx.js dagi `btSfx` orqali chaladi. Skript yuklanmagan bo'lsa — jim.
class Sfx {
  Sfx._();

  static JSObject? get _js {
    final o = globalContext['btSfx'];
    return o != null && o.isA<JSObject>() ? o as JSObject : null;
  }

  static bool get available => _js != null;

  static bool get muted {
    try {
      return _js?.callMethod<JSBoolean>('isMuted'.toJS).toDart ?? true;
    } catch (_) {
      return true;
    }
  }

  static set muted(bool value) {
    try {
      _js?.callMethod('setMuted'.toJS, value.toJS);
    } catch (_) {}
  }

  /// [name]: move — dona qo'yildi, capture — urib olindi. [delay] — soniyada.
  static void play(String name, {double delay = 0}) {
    try {
      _js?.callMethod('play'.toJS, name.toJS, delay.toJS);
    } catch (_) {}
  }
}
