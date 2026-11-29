// イベントの部屋のいちばん上（11/25 社長「スマホのこと考えてる？絵を多めに。もっとリアルに。写真が動くやつ、飼い主とペットのことも考えて」）
//  ・イベントごとの本物の写真を、画面の半分くらいの大きさで出す
//  ・その中を、参加している子の写真がゆっくり歩く（押すと、その子と飼い主のことが見られる）
//  ・自分の子は、参加するまでは端で待っていて、参加すると歩き出す
//  ・「動きを少なくする」設定の人には、動かさない
// 写真は Unsplash のもの（CIで assets/photos/ にそろえる。.github/workflows/check.yml）
import 'dart:math' as math;

import 'package:flutter/material.dart';

class StageWalker {
  const StageWalker({
    required this.id,
    required this.petName,
    required this.img,
    this.owner = '',
    this.me = false,
    this.waiting = false,
  });
  final String id;
  final String petName;
  final String img; // https://… か assets/…
  final String owner;
  final bool me;
  final bool waiting; // 自分の子で、まだ参加していない
}

ImageProvider stageImage(String src) =>
    src.startsWith('assets/') ? AssetImage(src) as ImageProvider : NetworkImage(src);

// イベントの写真
String eventPhotoOf(String roomId) {
  if (roomId.startsWith('fes_')) return 'assets/photos/ev_fes.jpg';
  return switch (roomId) {
    'challenge' => 'assets/photos/ev_challenge.jpg',
    'talk' => 'assets/photos/ev_talk.jpg',
    'photo' => 'assets/photos/ev_photo.jpg',
    _ => 'assets/photos/ev_challenge.jpg',
  };
}

class EventStage extends StatelessWidget {
  const EventStage({
    super.key,
    required this.photo,
    required this.colors,
    required this.header,
    required this.walkers,
    required this.onTapWalker,
    required this.topPad,
  });
  final String photo;
  final List<Color> colors;
  final Widget header;
  final List<StageWalker> walkers;
  final void Function(StageWalker) onTapWalker;
  final double topPad;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final moving = walkers.where((x) => !x.waiting).take(8).toList();
      final waiting = walkers.where((x) => x.waiting).take(1).toList();
      return Stack(fit: StackFit.expand, children: [
        Image(
          image: stageImage(photo),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: colors,
              ),
            ),
          ),
        ),
        // 文字を読みやすく（上と下を少し暗く）
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .45, .7, 1],
              colors: [Color(0xB0000000), Color(0x30000000), Color(0x10000000), Color(0x80000000)],
            ),
          ),
        ),
        Positioned(left: 20, right: 20, top: topPad, child: header),
        for (var i = 0; i < moving.length; i++)
          _Walker(
            key: ValueKey('walker_${moving[i].id}'),
            walker: moving[i],
            seed: i,
            count: moving.length,
            areaW: w,
            y: h * (.57 + (i % 3) * .09),
            onTap: () => onTapWalker(moving[i]),
          ),
        for (final x in waiting)
          Positioned(
            right: 14,
            bottom: 14,
            child: GestureDetector(onTap: () => onTapWalker(x), child: _PetBadge(walker: x, size: 58)),
          ),
      ]);
    });
  }
}

// 歩く子（写真の丸と、名前の札）
class _Walker extends StatefulWidget {
  const _Walker({
    super.key,
    required this.walker,
    required this.seed,
    required this.count,
    required this.areaW,
    required this.y,
    required this.onTap,
  });
  final StageWalker walker;
  final int seed, count;
  final double areaW, y;
  final VoidCallback onTap;

  @override
  State<_Walker> createState() => _WalkerState();
}

class _WalkerState extends State<_Walker> with SingleTickerProviderStateMixin {
  // みんな同じ速さで、間をあけて歩く（重ならないように）
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 26));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (still) {
      _c.stop();
    } else if (!_started) {
      _started = true;
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 62.0;
    final span = math.max(0.0, widget.areaW - size - 28);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final n = math.max(1, widget.count);
        // 列ごとに少しずらして、同じ列の子は均等に並ぶ
        final u = (_c.value + widget.seed / n + (widget.seed % 3) * .11) % 1;
        final going = u < .5;
        final t = Curves.easeInOutSine.transform(going ? u * 2 : (1 - u) * 2);
        final step = math.sin(u * math.pi * 2 * 14);
        return Positioned(
          left: 14 + span * t,
          top: widget.y - step.abs() * 4,
          child: Transform.rotate(angle: step * .05 * (going ? 1 : -1), child: child),
        );
      },
      child: GestureDetector(onTap: widget.onTap, child: _PetBadge(walker: widget.walker, size: size)),
    );
  }
}

class _PetBadge extends StatelessWidget {
  const _PetBadge({required this.walker, required this.size});
  final StageWalker walker;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ring = walker.me ? const Color(0xFFFFC83D) : Colors.white;
    return Opacity(
      opacity: walker.waiting ? .92 : 1,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ring, width: 3),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 4))],
            image: DecorationImage(image: stageImage(walker.img), fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: BoxConstraints(maxWidth: walker.waiting ? 140 : 96),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: walker.me ? const Color(0xFFFFC83D) : Colors.white.withValues(alpha: .93),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            walker.waiting ? '参加すると歩きます' : walker.petName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF3D2B1F)),
          ),
        ),
      ]),
    );
  }
}
