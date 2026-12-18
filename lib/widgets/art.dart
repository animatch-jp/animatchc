// 絵文字を絵として大きく出すのをやめる（12/18 社長「AIっぽい場所がないか調べなおして」）
// 大きな絵文字は、機械で作ったように見えやすい。かわりに、アプリの色にそろえた線の絵（アイコン）と、
// 自分で描いた肉球を使う。小さな文字の中の絵文字はそのまま。
import 'package:flutter/material.dart';

const _artColor = Color(0xFFE0784A);

const Map<String, IconData> _iconOf = {
  '🔍': Icons.search_rounded,
  '✅': Icons.check_circle_rounded,
  '📬': Icons.mark_email_unread_rounded,
  '🤝': Icons.volunteer_activism_rounded,
  '🚫': Icons.block_rounded,
  '🙏': Icons.mark_email_read_rounded,
  '🗺️': Icons.map_rounded,
  '🗺': Icons.map_rounded,
  '💬': Icons.chat_bubble_rounded,
  '🏥': Icons.local_hospital_rounded,
  '📷': Icons.photo_camera_rounded,
  '📸': Icons.photo_camera_rounded,
  '🎉': Icons.celebration_rounded,
  '🏢': Icons.apartment_rounded,
  '🥹': Icons.sentiment_dissatisfied_rounded,
  '👥': Icons.groups_rounded,
  '📋': Icons.assignment_rounded,
  '🔔': Icons.notifications_rounded,
  '🎯': Icons.flag_rounded,
  '🏅': Icons.military_tech_rounded,
  '🏆': Icons.emoji_events_rounded,
  '👑': Icons.workspace_premium_rounded,
  '🏠': Icons.home_rounded,
  '❤️': Icons.favorite_rounded,
  '💕': Icons.favorite_rounded,
  '📢': Icons.campaign_rounded,
  '🎂': Icons.cake_rounded,
  '🎪': Icons.festival_rounded,
  '🏮': Icons.festival_rounded,
  '☕': Icons.local_cafe_rounded,
  '📅': Icons.event_rounded,
  '🌸': Icons.local_florist_rounded,
  '🎄': Icons.park_rounded,
  '❓': Icons.help_rounded,
  '⚠️': Icons.warning_rounded,
  '🆘': Icons.sos_rounded,
};

/// 絵文字のかわりに出す絵。知らない絵文字のときは肉球。
class ArtIcon extends StatelessWidget {
  const ArtIcon(this.emoji, {super.key, this.size = 40, this.color});
  final String? emoji;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final e = (emoji ?? '').trim();
    final icon = _iconOf[e];
    final c = color ?? (const {'👑', '🏆', '🏅'}.contains(e) ? const Color(0xFFF2B01E) : _artColor);
    if (icon != null) return Icon(icon, size: size, color: c);
    return PawMark(size: size, color: c);
  }
}

/// 自分で描いた肉球
class PawMark extends StatelessWidget {
  const PawMark({super.key, this.size = 40, this.color = _artColor});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _PawPainter(color)));
}

class _PawPainter extends CustomPainter {
  _PawPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final p = Paint()..color = color;
    c.drawOval(Rect.fromCenter(center: Offset(w * .5, h * .66), width: w * .48, height: h * .38), p);
    for (final o in const [Offset(.22, .42), Offset(.39, .24), Offset(.61, .24), Offset(.78, .42)]) {
      c.drawOval(Rect.fromCenter(center: Offset(w * o.dx, h * o.dy), width: w * .17, height: h * .21), p);
    }
  }

  @override
  bool shouldRepaint(covariant _PawPainter old) => old.color != color;
}
