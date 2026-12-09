// イベントの部屋のいちばん上（11/25 社長「スマホのこと考えてる？絵を多めに。もっとリアルに。写真が動くやつ、飼い主とペットのことも考えて」）
//  ・イベントごとの本物の写真を、画面の半分くらいの大きさで出す
//  ・その中を、参加している子の写真がゆっくり歩く（押すと、その子と飼い主のことが見られる）
//  ・自分の子は、参加するまでは端で待っていて、参加すると歩き出す
//  ・「動きを少なくする」設定の人には、動かさない
//  ・12/1 社長「写真がちょっと狭すぎるから奥にも増やせるように見えるように」→ 奥行き：遠くの子は小さく上のほうを、近くの子は大きく下を歩く（4列・14匹まで）。足もとに影。入りきらない子は「ほか◯匹も参加中」
//  ・12/2 社長「見てる側も面白い要素を加えたり、何か起こるような行動をとったり。でも分かりにくいのはやめて」→
//      ① 歩いている子を押すと、ぴょんとはねてハートが出る（なでる）。そのあと、その子と飼い主のことが出る
//      ② 「おやつ」ボタン1つ：おやつが落ちて、近くの子が走って集まり、いちばん早く着いた子が食べる
//      ③ 本当に起きたことが写真の上で起こる（StageController）：だれかが「やった！」→ その子が跳んで紙ふぶき／
//         写真が出る → フラッシュ／ひとことが来る → その子のふきだし／お祭りの夜 → 花火
//      ④ 2匹がすれちがうと「こんにちは」のふきだし
//    動きは1つのタイマーでまとめて動かす（14匹でも軽く）
// 写真は Unsplash のもの（CIで assets/photos/ にそろえる。.github/workflows/check.yml）
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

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

// ---------- 写真の上で起こすこと（部屋の画面から呼ぶ） ----------

class StageHappening {
  const StageHappening(this.kind, {this.id, this.text, this.count = 1});
  final String kind; // cheer / say / flash / fireworks
  final String? id;
  final String? text;
  final int count;
}

class StageController extends ChangeNotifier {
  final List<StageHappening> _q = [];

  // その子が跳んで、紙ふぶき（だれかが「やった！」を押したとき）
  void cheer(String id, {String text = 'やった！'}) => _add(StageHappening('cheer', id: id, text: text));
  // その子のふきだし（ひとことが来たとき）
  void say(String id, String text) => _add(StageHappening('say', id: id, text: text));
  // カメラのフラッシュ（写真が出たとき）
  void flash() => _add(const StageHappening('flash'));
  // 花火
  void fireworks({int count = 3}) => _add(StageHappening('fireworks', count: count));

  void _add(StageHappening h) {
    _q.add(h);
    notifyListeners();
  }

  List<StageHappening> takeAll() {
    final l = List<StageHappening>.of(_q);
    _q.clear();
    return l;
  }
}

// ---------- いちばん上の写真と、歩く子たち ----------

class EventStage extends StatefulWidget {
  const EventStage({
    super.key,
    required this.photo,
    required this.colors,
    required this.header,
    required this.walkers,
    required this.onTapWalker,
    required this.topPad,
    this.moreCount = 0,
    this.controller,
    this.autoFireworks = false,
    this.showTreat = true,
    this.canTreat = true,
    this.onTreatLocked,
  });
  final String photo;
  final List<Color> colors;
  final Widget header;
  final List<StageWalker> walkers;
  final void Function(StageWalker) onTapWalker;
  final double topPad;
  final int moreCount; // 歩いていないけれど参加している子の数
  final StageController? controller;
  final bool autoFireworks; // お祭りの夜は、ときどき花火
  final bool showTreat;
  final bool canTreat; // 12/7 社長：おやつは参加した人だけ
  final VoidCallback? onTreatLocked;

  // 奥行きの列（0 がいちばん奥、1 がいちばん手前）
  static const lanes = [1.0, .62, .3, 0.0];

  @override
  State<EventStage> createState() => _EventStageState();
}

const _greetings = ['こんにちは', 'はじめまして', 'やあ！', 'いいお天気', 'またね'];
const _heartColor = Color(0xFFFF5C8A);
const _fwColors = [Color(0xFFFFD166), Color(0xFFFF6F91), Color(0xFF7AE7C7), Color(0xFFFFFFFF), Color(0xFF9AD0FF)];

class _Sim {
  _Sim(this.z, this.u, this.dir);
  final double z;
  double u; // 0〜1：歩ける幅のどこにいるか
  double dir; // 1 で右へ、-1 で左へ
  double phase = 0; // 足の動き
  double pause = 0; // 立ち止まっている残りの秒
  double hopT = -1; // 跳んでいる途中（0〜1）。-1 は跳んでいない
  int hops = 0; // のこりの回数
  double? target; // おやつに向かって走るとき
  double greetCool = 0;
  String? bubble;
  double bubbleT = 0;
}

class _Particle {
  _Particle(this.kind, this.x, this.y, this.vx, this.vy, this.life, this.color, {this.size = 6, this.rot = 0})
      : max = life;
  final int kind; // 0 ハート・1 紙ふぶき・2 おやつのかけら・3 花火
  double x, y, vx, vy, life, rot;
  final double max;
  final Color color;
  final double size;
}

class _Treat {
  _Treat(this.x, this.groundY);
  final double x, groundY;
  double fall = 0; // 0〜1 落ちている途中
  double left = 1; // 1 → 0 で食べ終わる
  String? eater;
  double wait = 0; // だれも来ないときの残り時間
}

class _EventStageState extends State<EventStage> with SingleTickerProviderStateMixin {
  final _rnd = math.Random();
  final Map<String, _Sim> _sims = {};
  final List<_Particle> _parts = [];
  final List<double> _fwQueue = []; // これから打ち上げる花火（のこり秒）
  _Treat? _treat;
  double _flash = 0;
  double _greetCool = 2;
  double _fwTimer = 3;
  double _w = 0, _h = 0;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _still = false;

  List<StageWalker> get _moving => widget.walkers.where((x) => !x.waiting).take(14).toList();

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onHappening);
  }

  @override
  void didUpdateWidget(covariant EventStage old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_onHappening);
      widget.controller?.addListener(_onHappening);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.of(context).disableAnimations;
    if (_still) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onHappening);
    _ticker.dispose();
    super.dispose();
  }

  // ---------- 大きさ・場所 ----------

  double _size(double z) => 30 + 34 * z;
  double _margin(double z) => 14 + (1 - z) * 34;
  double _span(double z) => math.max(0.0, _w - _size(z) - _margin(z) * 2);
  double _left(_Sim s) => _margin(s.z) + _span(s.z) * s.u;
  double _cx(_Sim s) => _left(s) + _size(s.z) / 2;
  double _laneY(double z) => _h * (.47 + z * .27);
  double _hopUp(_Sim s) => s.hopT < 0 ? 0 : math.sin(s.hopT * math.pi) * (10 + 14 * s.z);
  double _bob(_Sim s) => s.pause > 0 ? 0.0 : math.sin(s.phase).abs() * (2 + 3 * s.z);
  double _top(_Sim s) => _laneY(s.z) - _bob(s) - _hopUp(s);

  void _syncSims() {
    final moving = _moving;
    final ids = moving.map((x) => x.id).toSet();
    _sims.removeWhere((k, _) => !ids.contains(k));
    final perLane = math.max(1, (moving.length / 4).ceil());
    for (var i = 0; i < moving.length; i++) {
      final id = moving[i].id;
      if (_sims.containsKey(id)) continue;
      final slot = i ~/ 4;
      final u = ((slot + .5) / perLane + (_rnd.nextDouble() - .5) * .12).clamp(0.0, 1.0);
      _sims[id] = _Sim(EventStage.lanes[i % 4], u, _rnd.nextBool() ? 1 : -1)..phase = _rnd.nextDouble() * 6;
    }
  }

  // ---------- 起きたこと ----------

  // id が歩いていない子なら何もしない（ちがう子が動くと、まちがいになる）
  _Sim? _simOf(String? id) {
    if (id != null) return _sims[id];
    if (_sims.isEmpty) return null;
    final list = _sims.values.toList();
    return list[_rnd.nextInt(list.length)];
  }

  void _onHappening() {
    final c = widget.controller;
    if (c == null) return;
    final list = c.takeAll();
    if (_still || !mounted) return;
    for (final h in list) {
      switch (h.kind) {
        case 'cheer':
          {
            final s = _simOf(h.id);
            if (s == null) continue;
            s
              ..hops = 3
              ..hopT = 0
              ..pause = 1.4
              ..bubble = h.text
              ..bubbleT = 2.2;
            _confetti(_cx(s), _top(s));
          }
        case 'say':
          {
            final s = _simOf(h.id);
            if (s == null || h.text == null) continue;
            var t = h.text!.replaceAll('\n', ' ').trim();
            if (t.isEmpty) continue;
            if (t.runes.length > 14) t = '${String.fromCharCodes(t.runes.take(13))}…';
            s
              ..bubble = t
              ..bubbleT = 3.2
              ..pause = math.max(s.pause, 1.2);
          }
        case 'flash':
          {
            _flash = 1;
            for (var i = 0; i < 10; i++) {
              final a = _rnd.nextDouble() * math.pi * 2;
              _parts.add(_Particle(3, _w / 2, _h * .42, math.cos(a) * 120, math.sin(a) * 120, .7, Colors.white, size: 3));
            }
          }
        case 'fireworks':
          {
            for (var i = 0; i < h.count; i++) {
              _fwQueue.add(i * .55);
            }
          }
      }
    }
  }

  void _confetti(double x, double y) {
    final cols = [...widget.colors, const Color(0xFFFFD166), Colors.white, const Color(0xFFFF6F91)];
    for (var i = 0; i < 26; i++) {
      final a = -math.pi / 2 + (_rnd.nextDouble() - .5) * 2.2;
      final v = 120 + _rnd.nextDouble() * 160;
      _parts.add(_Particle(1, x, y, math.cos(a) * v, math.sin(a) * v, 1.3 + _rnd.nextDouble() * .5,
          cols[_rnd.nextInt(cols.length)],
          size: 5 + _rnd.nextDouble() * 4, rot: _rnd.nextDouble() * 6));
    }
  }

  void _hearts(double x, double y) {
    for (var i = 0; i < 4; i++) {
      _parts.add(_Particle(0, x + (_rnd.nextDouble() - .5) * 20, y, (_rnd.nextDouble() - .5) * 40,
          -70 - _rnd.nextDouble() * 40, 1.1 + _rnd.nextDouble() * .3, _heartColor,
          size: 11 + _rnd.nextDouble() * 6));
    }
  }

  void _burst() {
    final x = _w * (.18 + _rnd.nextDouble() * .64);
    final y = _h * (.12 + _rnd.nextDouble() * .2);
    final col = _fwColors[_rnd.nextInt(_fwColors.length)];
    const n = 28;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final v = 70 + _rnd.nextDouble() * 30;
      _parts.add(_Particle(3, x, y, math.cos(a) * v, math.sin(a) * v, 1.3, col, size: 2.6));
    }
  }

  // ---------- おやつ ----------

  void _dropTreat() {
    if (_treat != null || _sims.isEmpty || _w <= 0) return;
    const z = .62;
    final x = _w * (.2 + _rnd.nextDouble() * .6);
    final t = _Treat(x, _laneY(z) + _size(z) + 14)..wait = 6;
    _treat = t;
    // 近い子から4匹が走ってくる
    final near = _sims.entries.toList()..sort((a, b) => (_cx(a.value) - x).abs().compareTo((_cx(b.value) - x).abs()));
    for (final e in near.take(5)) {
      final s = e.value;
      final sp = _span(s.z);
      if (sp <= 0) continue;
      // 少しずつずらして、重ならないように
      final off = (near.indexOf(e) - 2) * _size(s.z) * .45;
      s
        ..target = ((x + off - _margin(s.z) - _size(s.z) / 2) / sp).clamp(0.0, 1.0)
        ..pause = 0;
    }
    setState(() {});
  }

  // ---------- 1こま ----------

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.016 : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (_w <= 0) return;

    for (final e in _sims.entries) {
      final s = e.value;
      final sp = _span(s.z);
      // 跳ぶ
      if (s.hopT >= 0) {
        s.hopT += dt / .42;
        if (s.hopT >= 1) {
          s.hops -= 1;
          s.hopT = s.hops > 0 ? 0 : -1;
        }
      }
      if (s.bubbleT > 0) {
        s.bubbleT -= dt;
        if (s.bubbleT <= 0) s.bubble = null;
      }
      if (s.greetCool > 0) s.greetCool -= dt;
      // おやつに向かって走る
      final tg = s.target;
      if (tg != null) {
        final tr = _treat;
        if (tr == null || tr.fall < 1) continue;
        final d = tg - s.u;
        final step = sp <= 0 ? 1.0 : (70 + 50 * s.z) / sp * dt;
        if (d.abs() <= step) {
          s.u = tg;
          if (tr.eater == null) {
            tr.eater = e.key;
          }
        } else {
          s.dir = d.sign;
          s.u += s.dir * step;
          s.phase += step * sp * .5;
        }
        continue;
      }
      if (s.pause > 0) {
        s.pause -= dt;
        if (s.pause <= 0 && _rnd.nextDouble() < .35) s.dir = -s.dir;
        continue;
      }
      // ふつうに歩く（奥の子ほどゆっくり）
      if (sp > 0) {
        final px = (16 + 20 * s.z) * dt;
        s.u += s.dir * px / sp;
        s.phase += px * .45;
        if (s.u >= 1) {
          s.u = 1;
          s.dir = -1;
        } else if (s.u <= 0) {
          s.u = 0;
          s.dir = 1;
        }
      }
      // ときどき立ち止まる（においをかぐ）
      if (_rnd.nextDouble() < .1 * dt) s.pause = .8 + _rnd.nextDouble() * 1.4;
    }

    // すれちがうと、あいさつ
    _greetCool -= dt;
    if (_greetCool <= 0) {
      final list = _sims.values.where((s) => s.target == null && s.hopT < 0 && s.greetCool <= 0).toList();
      outer:
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          final a = list[i], b = list[j];
          if ((a.z - b.z).abs() > .4 || a.dir == b.dir) continue;
          if ((_cx(a) - _cx(b)).abs() > (_size(a.z) + _size(b.z)) * .3) continue;
          final front = a.z >= b.z ? a : b;
          final back = identical(front, a) ? b : a;
          front
            ..bubble = _greetings[_rnd.nextInt(_greetings.length)]
            ..bubbleT = 1.8;
          for (final s in [a, b]) {
            s
              ..pause = 1.0
              ..greetCool = 14;
          }
          back.hopT = 0;
          back.hops = 1;
          _greetCool = 3.5;
          break outer;
        }
      }
    }

    // おやつ
    final t = _treat;
    if (t != null) {
      if (t.fall < 1) {
        t.fall = math.min(1, t.fall + dt / .55);
      } else if (t.eater != null) {
        t.left -= dt / 2.4;
        if (_rnd.nextDouble() < 12 * dt) {
          _parts.add(_Particle(2, t.x + (_rnd.nextDouble() - .5) * 14, t.groundY - 4, (_rnd.nextDouble() - .5) * 60,
              -40 - _rnd.nextDouble() * 50, .6, const Color(0xFFB9824A), size: 2.4));
        }
        if (t.left <= 0) {
          final eater = _sims[t.eater];
          for (final s in _sims.values) {
            if (s.target != null) {
              s
                ..target = null
                ..hopT = 0
                ..hops = 1
                ..pause = .6;
            }
          }
          if (eater != null) {
            eater
              ..hops = 2
              ..bubble = 'おいしい！'
              ..bubbleT = 1.6;
            _hearts(_cx(eater), _top(eater));
          }
          _treat = null;
        }
      } else {
        t.wait -= dt;
        if (t.wait <= 0) {
          for (final s in _sims.values) {
            s.target = null;
          }
          _treat = null;
        }
      }
    }

    // 花火
    if (widget.autoFireworks) {
      _fwTimer -= dt;
      if (_fwTimer <= 0) {
        _fwQueue.addAll([0, .5]);
        _fwTimer = 6 + _rnd.nextDouble() * 4;
      }
    }
    for (var i = _fwQueue.length - 1; i >= 0; i--) {
      _fwQueue[i] -= dt;
      if (_fwQueue[i] <= 0) {
        _fwQueue.removeAt(i);
        _burst();
      }
    }

    // つぶつぶ
    for (final p in _parts) {
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += dt * 5;
      switch (p.kind) {
        case 0:
          p.vy += 10 * dt;
        case 1:
          p.vy += 260 * dt;
          p.vx *= 1 - 1.6 * dt;
        case 2:
          p.vy += 320 * dt;
        default:
          p.vy += 40 * dt;
          p.vx *= 1 - .8 * dt;
      }
      p.life -= dt;
    }
    _parts.removeWhere((p) => p.life <= 0);
    if (_flash > 0) _flash = math.max(0, _flash - dt / .45);

    setState(() {});
  }

  // ---------- 画面 ----------

  void _tapWalker(StageWalker w) {
    final s = _sims[w.id];
    if (s != null && !_still) {
      s
        ..hopT = 0
        ..hops = 1
        ..pause = math.max(s.pause, .9);
      _hearts(_cx(s), _top(s));
      Future.delayed(const Duration(milliseconds: 420), () {
        if (mounted) widget.onTapWalker(w);
      });
    } else {
      widget.onTapWalker(w);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _w = c.maxWidth;
      _h = c.maxHeight;
      _syncSims();
      final moving = _moving;
      final waiting = widget.walkers.where((x) => x.waiting).take(1).toList();
      final hidden = widget.moreCount + widget.walkers.where((x) => !x.waiting).length - moving.length;
      // 奥の子から先にかく（手前の子が上に重なる）
      final order = [...moving]..sort((a, b) => (_sims[a.id]?.z ?? 0).compareTo(_sims[b.id]?.z ?? 0));
      final t = _treat;
      return Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
        Image(
          image: stageImage(widget.photo),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: widget.colors,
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
        Positioned(left: 20, right: 20, top: widget.topPad, child: widget.header),
        for (final w in order)
          if (_sims[w.id] != null) _walker(w, _sims[w.id]!),
        // おやつ（よく見えるように、子たちの上にかく。足もとに影）
        if (t != null)
          Positioned(
            left: t.x - 24,
            top: t.groundY - 20 - (1 - Curves.bounceOut.transform(t.fall)) * (t.groundY - _h * .25),
            child: IgnorePointer(
              child: Opacity(
                opacity: t.left.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: .6 + .4 * t.left.clamp(0.0, 1.0),
                  child: const CustomPaint(size: Size(48, 24), painter: _BonePainter()),
                ),
              ),
            ),
          ),
        // ふきだし（いちばん上に重ねる）
        for (final w in order)
          if (_sims[w.id]?.bubble != null) _bubble(_sims[w.id]!),
        IgnorePointer(child: CustomPaint(painter: _PartsPainter(_parts))),
        if (_flash > 0)
          IgnorePointer(
            child: ColoredBox(color: Colors.white.withValues(alpha: (_flash * .85).clamp(0.0, 1.0))),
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
        if (widget.showTreat && !_still && _sims.isNotEmpty)
          // 自分の子が右下で待っているときは、左下（「ほか◯匹」の上）に置いて重ならないように
          Positioned(
            right: waiting.isEmpty ? 14 : null,
            left: waiting.isEmpty ? null : 14,
            bottom: waiting.isEmpty || hidden <= 0 ? 14 : 50,
            child: _TreatButton(
              busy: t != null,
              locked: !widget.canTreat,
              onTap: widget.canTreat ? _dropTreat : (widget.onTreatLocked ?? () {}),
            ),
          ),
        for (final x in waiting)
          Positioned(
            right: 14,
            bottom: 14,
            child: GestureDetector(onTap: () => widget.onTapWalker(x), child: _PetBadge(walker: x, size: 58)),
          ),
      ]);
    });
  }

  Widget _walker(StageWalker w, _Sim s) {
    final z = s.z;
    final size = _size(z);
    final step = math.sin(s.phase);
    final tilt = s.pause > 0 ? 0.0 : step * .05 * s.dir;
    return Positioned(
      key: ValueKey('walker_${w.id}'),
      left: _left(s),
      top: _top(s),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _tapWalker(w),
        child: Opacity(
          opacity: .82 + .18 * z,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.rotate(angle: tilt, child: _PetBadge(walker: w, size: size, small: z < .3)),
            // 足もとの影（跳ぶと小さくなる）
            Transform.translate(
              offset: Offset(0, _hopUp(s)),
              child: Container(
                width: size * .7 * (1 - _hopUp(s) / 60),
                height: 4 + 3 * z,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .28),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bubble(_Sim s) {
    final cx = _cx(s);
    const maxW = 150.0;
    final double right = _w - maxW - 6 > 6 ? _w - maxW - 6 : 6.0;
    final left = (cx - maxW / 2).clamp(6.0, right);
    final fade = (s.bubbleT / .3).clamp(0.0, 1.0);
    return Positioned(
      left: left,
      width: maxW,
      top: _top(s) - 34,
      child: IgnorePointer(
        child: Opacity(
          opacity: fade,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Text(s.bubble ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF3D2B1F))),
              ),
              CustomPaint(size: const Size(12, 6), painter: _TailPainter()),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TreatButton extends StatefulWidget {
  const _TreatButton({required this.busy, required this.onTap, this.locked = false});
  final bool busy;
  final bool locked; // 参加していないと、押すと「参加すると投げられます」
  final VoidCallback onTap;

  @override
  State<_TreatButton> createState() => _TreatButtonState();
}

class _TreatButtonState extends State<_TreatButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.busy ? null : widget.onTap,
      child: AnimatedScale(
        scale: _down ? .93 : 1,
        duration: const Duration(milliseconds: 90),
        child: AnimatedOpacity(
          opacity: widget.busy ? .55 : 1,
          duration: const Duration(milliseconds: 200),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 3))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const CustomPaint(size: Size(26, 13), painter: _BonePainter()),
              const SizedBox(width: 6),
              const Text('おやつ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF3D2B1F))),
              if (widget.locked) ...[
                const SizedBox(width: 4),
                Icon(Icons.lock_rounded, size: 15, color: Colors.grey[600]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

// ほねの形のおやつ（ほかの画面でも使う）
class BoneIcon extends StatelessWidget {
  const BoneIcon({super.key, this.width = 32});
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, width / 2), painter: const _BonePainter());
}

class _BonePainter extends CustomPainter {
  const _BonePainter();

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.height * .3;
    final body = Paint()..color = const Color(0xFFE9C38E);
    final edge = Paint()
      ..color = const Color(0xFFB9824A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(RRect.fromLTRBR(r * 1.3, s.height * .3, s.width - r * 1.3, s.height * .7, Radius.circular(r)))
      ..addOval(Rect.fromCircle(center: Offset(r * 1.1, s.height * .3), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(r * 1.1, s.height * .7), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(s.width - r * 1.1, s.height * .3), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(s.width - r * 1.1, s.height * .7), radius: r));
    canvas.drawShadow(path, Colors.black, 2, false);
    canvas.drawPath(path, body);
    canvas.drawPath(path, edge);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width / 2, s.height)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PartsPainter extends CustomPainter {
  _PartsPainter(this.parts);
  final List<_Particle> parts;

  Path _heart(double x, double y, double s) {
    final p = Path();
    p.moveTo(x, y + s * .35);
    p.cubicTo(x - s * .6, y - s * .05, x - s * .35, y - s * .55, x, y - s * .2);
    p.cubicTo(x + s * .35, y - s * .55, x + s * .6, y - s * .05, x, y + s * .35);
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in parts) {
      final a = (p.life / p.max).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withValues(alpha: p.kind == 1 ? math.min(1.0, a * 2) : a);
      switch (p.kind) {
        case 0:
          canvas.drawPath(_heart(p.x, p.y, p.size), paint);
        case 1:
          canvas.save();
          canvas.translate(p.x, p.y);
          canvas.rotate(p.rot);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * .55), paint);
          canvas.restore();
        case 2:
          canvas.drawCircle(Offset(p.x, p.y), p.size, paint);
        default:
          canvas.drawCircle(Offset(p.x, p.y), p.size, paint);
          canvas.drawCircle(Offset(p.x - p.vx * .04, p.y - p.vy * .04), p.size * .6,
              Paint()..color = p.color.withValues(alpha: a * .45));
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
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
