// イベントの部屋のいちばん上（11/25 社長「スマホのこと考えてる？絵を多めに。もっとリアルに。写真が動くやつ、飼い主とペットのことも考えて」）
//  ・イベントごとの本物の写真を、画面の半分くらいの大きさで出す
//  ・その中を、参加している子の写真がゆっくり歩く（押すと、その子と飼い主のことが見られる）
//  ・自分の子は、参加するまでは端で待っていて、参加すると歩き出す
//  ・「動きを少なくする」設定の人には、動かさない
//  ・12/1 社長「写真がちょっと狭すぎるから奥にも増やせるように見えるように」→ 奥行き：遠くの子は小さく上のほうを、近くの子は大きく下を歩く（4列・14匹まで）。足もとに影。入りきらない子は「ほか◯匹も参加中」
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
    this.moreCount = 0,
  });
  final String photo;
  final List<Color> colors;
  final Widget header;
  final List<StageWalker> walkers;
  final void Function(StageWalker) onTapWalker;
  final double topPad;
  final int moreCount; // 歩いていないけれど参加している子の数

  // 奥行きの列（0 がいちばん奥、1 がいちばん手前）
  static const _lanes = [1.0, .62, .3, 0.0];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final moving = walkers.where((x) => !x.waiting).take(14).toList();
      final waiting = walkers.where((x) => x.waiting).take(1).toList();
      final hidden = moreCount + walkers.where((x) => !x.waiting).length - moving.length;
      // 奥の子から先にかく（手前の子が上に重なる）
      final order = List.generate(moving.length, (i) => i)
        ..sort((a, b) => _lanes[a % 4].compareTo(_lanes[b % 4]));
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
              stops: [0, .4, .7, 1],
              colors: [Color(0xB0000000), Color(0x28000000), Color(0x10000000), Color(0x80000000)],
            ),
          ),
        ),
        Positioned(left: 20, right: 20, top: topPad, child: header),
        for (final i in order)
          _Walker(
            key: ValueKey('walker_${moving[i].id}'),
            walker: moving[i],
            seed: i,
            count: moving.length,
            areaW: w,
            depth: _lanes[i % 4],
            y: h * (.47 + _lanes[i % 4] * .27),
            onTap: () => onTapWalker(moving[i]),
          ),
        if (hidden > 0)
          Positioned(
            left: 14,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .45),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text('ほか $hidden匹も参加中',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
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

// 歩く子（写真の丸と、名前の札）。depth が小さいほど奥で、小さく・ゆっくり・せまい幅を歩く
class _Walker extends StatefulWidget {
  const _Walker({
    super.key,
    required this.walker,
    required this.seed,
    required this.count,
    required this.areaW,
    required this.depth,
    required this.y,
    required this.onTap,
  });
  final StageWalker walker;
  final int seed, count;
  final double areaW, y, depth;
  final VoidCallback onTap;

  @override
  State<_Walker> createState() => _WalkerState();
}

class _WalkerState extends State<_Walker> with SingleTickerProviderStateMixin {
  // 奥の子ほどゆっくり（遠くに見える）
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (26000 + (1 - widget.depth) * 12000).round()),
  );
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
    final z = widget.depth;
    final size = 30 + 34 * z;
    final margin = 14 + (1 - z) * 34;
    final span = math.max(0.0, widget.areaW - size - margin * 2);
    final perLane = math.max(1, (widget.count / 4).ceil());
    final slot = widget.seed ~/ 4;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        // 同じ列の子は、間をあけて歩く（重ならないように）
        final u = (_c.value + slot / perLane + (widget.seed % 4) * .17) % 1;
        final going = u < .5;
        final t = Curves.easeInOutSine.transform(going ? u * 2 : (1 - u) * 2);
        final step = math.sin(u * math.pi * 2 * (10 + 4 * z));
        return Positioned(
          left: margin + span * t,
          top: widget.y - step.abs() * (2 + 3 * z),
          child: Transform.rotate(angle: step * .05 * (going ? 1 : -1), child: child),
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Opacity(
          opacity: .82 + .18 * z,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _PetBadge(walker: widget.walker, size: size, small: z < .3),
            // 足もとの影（地面に立って見える）
            Container(
              width: size * .7,
              height: 4 + 3 * z,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .28),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _PetBadge extends StatelessWidget {
  const _PetBadge({required this.walker, required this.size, this.small = false});
  final StageWalker walker;
  final double size;
  final bool small; // いちばん奥の子は、名前の札を小さく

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
            border: Border.all(color: ring, width: small ? 2 : 3),
            boxShadow: [BoxShadow(color: const Color(0x66000000), blurRadius: small ? 4 : 10, offset: Offset(0, small ? 2 : 4))],
            image: DecorationImage(image: stageImage(walker.img), fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          constraints: BoxConstraints(maxWidth: walker.waiting ? 140 : (small ? 64 : 96)),
          padding: EdgeInsets.symmetric(horizontal: small ? 5 : 8, vertical: small ? 1 : 2),
          decoration: BoxDecoration(
            color: walker.me ? const Color(0xFFFFC83D) : Colors.white.withValues(alpha: .93),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            walker.waiting ? '参加すると歩きます' : walker.petName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: small ? 9 : 11, fontWeight: FontWeight.w900, color: const Color(0xFF3D2B1F)),
          ),
        ),
      ]),
    );
  }
}
