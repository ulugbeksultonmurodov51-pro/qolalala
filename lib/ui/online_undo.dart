import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../net/online_match.dart';
import 'kit.dart';

/// Onlayn o'yinda "yurishni qaytarish" tugmasi: raqibdan ruxsat so'raydi.
class OnlineUndoButton extends StatelessWidget {
  final OnlineMatch match;

  /// O'yin davom etyaptimi.
  final bool playing;
  const OnlineUndoButton({super.key, required this.match, required this.playing});

  @override
  Widget build(BuildContext context) {
    final undoBy = match.undoBy;
    final ask = match.askUndo;
    if (undoBy == null || ask == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([undoBy, match.moves, match.left]),
      builder: (_, _) {
        // Kamida bitta o'z yurishim bo'lishi kerak
        final mine = match.moves.value.length >= (match.iAmFirst ? 1 : 2);
        final can = playing && mine && undoBy.value == null && match.left.value == null;
        return IconButton(
          key: const ValueKey('online-undo'),
          tooltip: "Yurishni qaytarish (raqib rozi bo'lsa)",
          icon: const Icon(Icons.undo_rounded),
          onPressed: can
              ? () {
                  HapticFeedback.selectionClick();
                  ask();
                }
              : null,
        );
      },
    );
  }
}

/// Qaytarish so'rovi oynachasi: raqib so'rasa — "Roziman / Yo'q",
/// o'zim so'rasam — kutish va bekor qilish. Natijani ham aytadi.
class OnlineUndoPanel extends StatefulWidget {
  final OnlineMatch match;
  const OnlineUndoPanel({super.key, required this.match});

  @override
  State<OnlineUndoPanel> createState() => _OnlineUndoPanelState();
}

class _OnlineUndoPanelState extends State<OnlineUndoPanel> {
  String? _by;

  /// So'rov paytidagi yurishlar soni.
  int _askedAt = 0;
  bool _cancelled = false;

  OnlineMatch get _m => widget.match;

  @override
  void initState() {
    super.initState();
    _by = _m.undoBy?.value;
    _askedAt = _m.moves.value.length;
    _m.undoBy?.addListener(_onChange);
  }

  @override
  void didUpdateWidget(covariant OnlineUndoPanel old) {
    super.didUpdateWidget(old);
    if (old.match == widget.match) return;
    old.match.undoBy?.removeListener(_onChange);
    _by = _m.undoBy?.value;
    _askedAt = _m.moves.value.length;
    _m.undoBy?.addListener(_onChange);
  }

  @override
  void dispose() {
    _m.undoBy?.removeListener(_onChange);
    super.dispose();
  }

  /// So'rov paytida [uid] ning navbati edimi.
  bool _wasTurnOf(String uid) => _askedAt.isEven == (uid == _m.first);

  void _onChange() {
    final by = _m.undoBy?.value;
    final now = _m.moves.value.length;
    if (by != null) {
      _askedAt = now;
      if (by != _m.myUid) HapticFeedback.mediumImpact();
    } else if (_by == _m.myUid && _m.left.value == null) {
      if (now < _askedAt) {
        _toast('Yurish qaytarildi');
      } else if (!_cancelled && (now == _askedAt || !_wasTurnOf(_m.myUid))) {
        _toast("${_m.nameOf(_m.opponent)} rozi bo'lmadi");
      }
    }
    _cancelled = false;
    setState(() => _by = by);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final by = _by;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
          child: child,
        ),
      ),
      child: by == null
          ? const SizedBox.shrink()
          : KeyedSubtree(
              key: ValueKey('undo-$by'),
              child: _card(by == _m.myUid ? _waiting() : _question(by)),
            ),
    );
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: const Color(0xFF26323A),
          border: Border.all(color: Colors.white24),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 20, offset: Offset(0, 8)),
          ],
        ),
        child: child,
      );

  Widget _waiting() => Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('${_m.nameOf(_m.opponent)} javobini kutyapmiz…',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          TextButton(
            key: const ValueKey('undo-cancel'),
            onPressed: () {
              _cancelled = true;
              _m.cancelUndo?.call();
            },
            child: const Text('Bekor qilish'),
          ),
        ],
      );

  Widget _question(String by) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("${_m.nameOf(by)} yurishini qaytarmoqchi. Rozimisiz?",
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
          // Men javob yurishimni qilib bo'lganman — u ham qaytadi
          if (_wasTurnOf(by))
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('Sizning oxirgi yurishingiz ham qaytadi',
                  style: TextStyle(color: Colors.white60, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GameButton(
                  key: const ValueKey('undo-no'),
                  label: "Yo'q",
                  outlined: true,
                  colors: const [Colors.white70, Colors.white70],
                  onPressed: () => _m.answerUndo?.call(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GameButton(
                  key: const ValueKey('undo-yes'),
                  label: 'Roziman',
                  colors: const [Color(0xFF66BB6A), Color(0xFF2E7D32)],
                  onPressed: () => _m.answerUndo?.call(true),
                ),
              ),
            ],
          ),
        ],
      );
}
