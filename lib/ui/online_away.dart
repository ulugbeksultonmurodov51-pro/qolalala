import 'package:flutter/material.dart';

/// Uzilgan raqibni server shuncha soniya kutadi (serverdagi `kAwayWait` bilan bir xil).
const kAwaySeconds = 15;

/// Raqib ilovani yopdi yoki aloqasi uzildi: darhol xabar va qolgan vaqt.
/// Qaytib kelmasa — server uni chiqib ketgan deb hisoblaydi va siz yutasiz.
class OnlineAwayBanner extends StatelessWidget {
  final String name;
  const OnlineAwayBanner({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: kAwaySeconds.toDouble(), end: 0),
          duration: const Duration(seconds: kAwaySeconds),
          builder: (_, left, _) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: const Color(0xFF7A2230),
              border: Border.all(color: const Color(0xFFFF8A8A)),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 6)),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.logout_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text("$name o'yindan chiqdi",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Text('${left.ceil()} s kutamiz',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
