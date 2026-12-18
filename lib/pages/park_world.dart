// 12/18 どうぶつ公園の最初の画面を作り直し（社長「歩くのはいい。でも狭い。公園の絵と画面ぜんたいが全然」
//  「人はプロフィールの写真、ペットも写真」「でっかい池はいらない。端に小さく」「家の形が全然」→ 新しい形で「そんな感じ」）
//  ・画面いっぱいの広い公園。少しななめ上から見た絵（assets/park2/world.webp。tools/park_art2/ で作る）
//  ・開くと、自分は下の入口の門から入ってきて、道を歩きはじめる。画面は自分を追いかける。指で動かして見て回れる
//  ・人の頭はプロフィールの写真、ペットの顔はその子の写真。写真がない人は人の形の絵
//  ・すれちがうと、2人とも少し止まってハート。下に相手のカード
//  ・場所の名前は白い札（何匹いるか・開催中）。場所の一覧は下の「場所をえらぶ」ボタンから
part of 'animal_park.dart';

const _worldAsset = 'assets/park2/world.webp';
const _wW = 900.0, _wH = 1800.0, _wK = 0.72; // 世界の大きさ（たては画面で 0.72 倍）
const _wMapH = _wH * _wK;

// 道（世界の座標）：まんなかの大きな輪と、入口の道
class _WPath {
  _WPath(this.pts) {
    len.add(0);
    for (var i = 1; i < pts.length; i++) {
      len.add(len.last + (pts[i] - pts[i - 1]).distance);
    }
  }
  final List<Offset> pts;
  final List<double> len = [];
  double get total => len.last;

  // 距離 s の場所と、進む向き
  (Offset, Offset) at(double s, {bool loop = true}) {
    var d = loop ? ((s % total) + total) % total : s.clamp(0.0, total);
    var i = 1;
    while (i < len.length - 1 && len[i] < d) {
      i++;
    }
    final a = pts[i - 1], b = pts[i];
    final seg = len[i] - len[i - 1];
    final f = seg == 0 ? 0.0 : (d - len[i - 1]) / seg;
    return (Offset.lerp(a, b, f)!, b - a);
  }
}

final _wLoop = _WPath([
  for (var i = 0; i <= 200; i++)
    Offset(450 + math.cos(math.pi / 2 + i / 200 * math.pi * 2) * 300,
        960 + math.sin(math.pi / 2 + i / 200 * math.pi * 2) * 420),
]);
final _wEntry = _WPath([const Offset(450, 1800), const Offset(450, 1390)]);

// 場所：札の位置・押せる四角・そこにいる子が立つ場所
class _WSpot {
  const _WSpot(this.key, this.label, this.lx, this.ly, this.hit, this.stand);
  final String key, label;
  final double lx, ly;
  final Rect hit;
  final Offset stand;
}

const _wSpots = [
  _WSpot('areas', 'どうぶつエリア', 450, 150, Rect.fromLTRB(270, 170, 630, 440), Offset(450, 330)),
  _WSpot('photo', '写真スタジオ', 130, 560, Rect.fromLTRB(30, 560, 240, 710), Offset(200, 730)),
  _WSpot('yatai', '屋台', 770, 575, Rect.fromLTRB(630, 590, 900, 720), Offset(770, 740)),
  _WSpot('tent', '相談テント', 105, 860, Rect.fromLTRB(20, 860, 200, 1010), Offset(170, 1040)),
  _WSpot('bench', 'ベンチ広場', 830, 940, Rect.fromLTRB(720, 950, 900, 1150), Offset(830, 1090)),
  _WSpot('org', '保護団体の家', 150, 1268, Rect.fromLTRB(30, 1270, 290, 1440), Offset(220, 1460)),
  _WSpot('info', '案内所', 770, 1330, Rect.fromLTRB(690, 1330, 870, 1450), Offset(720, 1470)),
];
// 企業のお店（まだどこも入っていない）
const _wShop = _WSpot('shop', 'お店', 800, 1150, Rect.fromLTRB(720, 1160, 890, 1280), Offset(760, 1290));

// 服の色（その人の id から決める）
const _shirts = [
  Color(0xFF5B8DEF), Color(0xFF7CC49A), Color(0xFFF2C14E), Color(0xFFB493D9),
  Color(0xFFE8836F), Color(0xFF4FB3BF), Color(0xFFE57AA0), Color(0xFF8D9AA6),
];
const _pants = [Color(0xFF3D4A63), Color(0xFF5A4636), Color(0xFF4A4A55), Color(0xFF55606E)];

int _hashOf(String s) {
  var h = 7;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

// 動物の種類から、体の形と色
(String, Color) _petLook(Map<String, dynamic> d, int h) {
  final a = (d['animal'] as String? ?? '');
  final kind = a.contains('猫') || a.contains('ねこ')
      ? 'cat'
      : (a.contains('うさぎ') || a.contains('ウサギ'))
          ? 'rabbit'
          : 'dog';
  const cols = [Color(0xFFE2B07A), Color(0xFFF1E7D6), Color(0xFF8F857B), Color(0xFF3A3330), Color(0xFFD99A55), Color(0xFFB9A48E)];
  return (kind, cols[h % cols.length]);
}

// ---------- 写真を ui.Image にして持っておく ----------
class _PhotoCache {
  _PhotoCache(this.onLoad);
  final VoidCallback onLoad;
  final Map<String, ui.Image?> _m = {};
  final List<ImageStream> _streams = [];

  ui.Image? get(String? src) {
    if (src == null || src.isEmpty) return null;
    if (_m.containsKey(src)) return _m[src];
    _m[src] = null;
    final stream = stageImage(src).resolve(ImageConfiguration.empty);
    _streams.add(stream);
    stream.addListener(ImageStreamListener((info, _) {
      _m[src] = info.image;
      onLoad();
    }, onError: (_, __) {}));
    return null;
  }
}

// ---------- 歩く人 ----------
class _Walker {
  _Walker(this.v, this.h)
      : shirt = _shirts[h % _shirts.length],
        pant = _pants[(h >> 3) % _pants.length],
        s0 = (h % 1000) / 1000 * 2400,
        dir = h % 2 == 0 ? 1 : -1;
  final _Visitor v;
  final int h;
  final Color shirt, pant;
  final double s0;
  final int dir;
  double pauseUntil = 0, pausedAt = 0, lost = 0; // すれちがいで止まった分
  Offset pos = Offset.zero, vel = const Offset(1, 0);
  bool walking = true;
}

class _ParkWorld extends StatefulWidget {
  const _ParkWorld({
    required this.all,
    required this.uid,
    required this.preview,
    required this.onOpen,
    required this.liveAt,
  });
  final List<_Visitor> all;
  final String? uid;
  final bool preview;
  final void Function(String key) onOpen;
  final bool Function(String key, DateTime now) liveAt;

  @override
  State<_ParkWorld> createState() => _ParkWorldState();
}

class _ParkWorldState extends State<_ParkWorld> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final _PhotoCache _photos = _PhotoCache(() {
    if (mounted) setState(() {});
  });
  ui.Image? _world;
  double _t = 0;
  Duration _last = Duration.zero;
  Offset _cam = Offset.zero;
  bool _follow = true;
  bool _camReady = false;
  final Map<String, _Walker> _walkers = {};
  String? _myPhoto;
  // じぶん
  double _meS = 0, _mePauseUntil = 0;
  Offset _mePos = const Offset(450, 1800), _meVel = const Offset(0, -1);
  // すれちがい（12/18 社長「マッチングアプリみたいにせず、動物好きが押したくなる作りに」）
  //  ・カードはペットが主役（飼い主の顔は出さない）。ハートではなく「肉球タッチ」
  //  ・出会った子は「すれちがい帳」にたまる（上のバーの本のマーク）
  final Map<String, double> _metAt = {};
  final Map<String, _Visitor> _book = {};
  final Set<String> _touched = {};
  double _touchAt = -10, _bookPopAt = -10;
  _Walker? _cardOf;
  double _cardAt = -10, _heartAt = -10;
  Offset _heartPos = Offset.zero;

  static const _enterSec = 3.4, _speed = 62.0, _meSpeed = 72.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    _loadWorld();
    _loadMyPhoto();
  }

  Future<void> _loadWorld() async {
    final s = const AssetImage(_worldAsset).resolve(ImageConfiguration.empty);
    s.addListener(ImageStreamListener((info, _) {
      if (mounted) setState(() => _world = info.image);
    }, onError: (_, __) {}));
  }

  Future<void> _loadMyPhoto() async {
    if (widget.preview) {
      _myPhoto = 'assets/park2/face2.jpg';
      return;
    }
    final uid = widget.uid;
    if (uid == null) return;
    try {
      final d = await _userDoc(uid).get();
      final u = d.data()?['profileImageUrl'];
      if (u is String && _cloudinary(u) && mounted) setState(() => _myPhoto = u);
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.of(context).disableAnimations;

  void _tick(Duration now) {
    var dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt > 0.1) dt = 0.1;
    if (!mounted) return;
    if (_world == null) return; // 絵が出るまで、入口で待つ
    _t += dt;
    _step(dt);
    setState(() {});
  }

  _Visitor? get _meV {
    for (final v in widget.all) {
      if (v.id == widget.uid) return v;
    }
    return null;
  }

  void _step(double dt) {
    final still = _still;
    // じぶん：入口の門から入って、道を歩く
    if (still) {
      final (p, v) = _wLoop.at(0);
      _mePos = _rightOf(p, v, 1);
      _meVel = v;
    } else if (_t < _enterSec) {
      final (p, v) = _wEntry.at(_wEntry.total * (_t / _enterSec), loop: false);
      _mePos = p + const Offset(-14, 0);
      _meVel = v;
    } else {
      if (_t > _mePauseUntil) _meS += _meSpeed * dt;
      final (p, v) = _wLoop.at(_meS);
      _mePos = _rightOf(p, v, 1);
      _meVel = v;
    }
    // ほかの人
    final ids = <String>{};
    for (final v in widget.all) {
      if (v.id == widget.uid) continue;
      ids.add(v.id);
      final w = _walkers.putIfAbsent(v.id, () => _Walker(v, _hashOf(v.id)));
      final at = v.data()['at'] as String? ?? '';
      final spot = _wSpots.where((s) => s.key == at).firstOrNull;
      if (spot != null) {
        // 場所にいる子は、その前で少しうろうろ
        final k = w.h % 7;
        final r = 18.0 + (w.h % 5) * 6;
        final a = (w.h % 360) * math.pi / 180 + (still ? 0 : _t * 0.25 * (k.isEven ? 1 : -1));
        w.pos = spot.stand + Offset(math.cos(a) * r * 1.4, math.sin(a) * r);
        w.vel = Offset(-math.sin(a), math.cos(a)) * (k.isEven ? 1 : -1);
        w.walking = !still;
        continue;
      }
      if (_t < w.pauseUntil) {
        w.lost += dt;
        w.walking = false;
      } else {
        w.walking = !still;
      }
      final s = w.s0 + w.dir * _speed * (still ? 0 : (_t - w.lost));
      final (p, tan) = _wLoop.at(s);
      final vel = tan * w.dir.toDouble();
      w.pos = _rightOf(p, vel, 1);
      w.vel = vel;
      // すれちがい
      if (!still && _t > _enterSec && (w.pos - _mePos).distance < 46 && (_metAt[w.v.id] ?? -100) < _t - 40) {
        final opposite = (vel.dx * _meVel.dx + vel.dy * _meVel.dy) < 0;
        if (opposite) {
          _metAt[w.v.id] = _t;
          w.pauseUntil = _t + 1.3;
          _mePauseUntil = _t + 1.3;
          _cardOf = w;
          _cardAt = _t;
          if (!_book.containsKey(w.v.id)) _bookPopAt = _t;
          _book[w.v.id] = w.v;
          _heartAt = _t;
          _heartPos = Offset.lerp(w.pos, _mePos, .5)!;
        }
      }
    }
    _walkers.removeWhere((k, _) => !ids.contains(k));
    if (_cardOf != null && _t - _cardAt > (_touched.contains(_cardOf!.v.id) ? 3.5 : 7)) _cardOf = null;
  }

  Offset _rightOf(Offset p, Offset v, double side) {
    final l = v.distance == 0 ? 1.0 : v.distance;
    return p + Offset(-v.dy / l, v.dx / l) * 22 * side;
  }

  // ---------- 画面 ----------
  double _zoom(Size s) => math.max(1.0, s.width / _wW);

  Offset _toScreen(Offset w, double z) => Offset(w.dx * z, w.dy * _wK * z) - _cam;
  Offset _toWorld(Offset s, double z) => Offset((s.dx + _cam.dx) / z, (s.dy + _cam.dy) / z / _wK);

  void _clampCam(Size size, double z) {
    _cam = Offset(
      _cam.dx.clamp(0.0, math.max(0.0, _wW * z - size.width)),
      _cam.dy.clamp(0.0, math.max(0.0, _wMapH * z - size.height)),
    );
  }

  void _tapAt(Offset local, Size size) {
    final z = _zoom(size);
    final w = _toWorld(local, z);
    // 人やペットを押した
    _Walker? best;
    var bd = 40.0;
    for (final x in _walkers.values) {
      final d = (x.pos - w).distance;
      if (d < bd) {
        bd = d;
        best = x;
      }
    }
    if (best != null) {
      _openTag(best.v);
      return;
    }
    for (final s in _wSpots) {
      if (s.hit.contains(w)) {
        widget.onOpen(s.key);
        return;
      }
    }
    if (_wShop.hit.contains(w)) _shopSoon();
  }

  void _shopSoon() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ここには、動物にやさしいお店が入ります。いまは準備中です')));
  }

  void _openTag(_Visitor d) {
    if (widget.preview) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _NameTagSheet(doc: d, me: _meV, myUid: widget.uid),
    );
  }

  Future<void> _touch(_Walker w) async {
    if (_touched.contains(w.v.id)) return;
    setState(() {
      _touched.add(w.v.id);
      _touchAt = _t;
      _cardAt = _t - 2; // 少しのあいだ出しておく
      w.pauseUntil = _t + 1.2;
    });
    final uid = widget.uid;
    if (widget.preview || uid == null || _meV == null) return;
    try {
      // 相手の画面では、うちの子の上に「肉球タッチ」のふきだしが出る
      await _userDoc(uid).update({
        'park.say': '肉球タッチ',
        'park.sayAt': FieldValue.serverTimestamp(),
        'park.to': w.v.id,
        'park.updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('肉球タッチのエラー: $e');
    }
  }

  void _openBook() {
    final list = _book.values.toList().reversed.toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFFFFDF9),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFDDD2C6), borderRadius: BorderRadius.circular(3)))),
            const SizedBox(height: 14),
            Row(children: [
              const Icon(Icons.menu_book_rounded, color: _orange, size: 22),
              const SizedBox(width: 8),
              const Text('すれちがい帳', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _ink)),
              const Spacer(),
              Text('きょう ${list.length}匹', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _orange)),
            ]),
            const SizedBox(height: 14),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE6DCCF), width: 2)),
                        child: const Icon(Icons.pets, color: Color(0xFFE6DCCF)),
                      ),
                    ),
                ]),
              )
            else
              Wrap(spacing: 14, runSpacing: 14, children: [
                for (final v in list)
                  SizedBox(
                    width: 66,
                    child: Column(children: [
                      Stack(clipBehavior: Clip.none, children: [
                        _round(v.data()['petImage'] as String?, 62, const Color(0xFFF3E9DD)),
                        if (_touched.contains(v.id))
                          Positioned(
                            right: -4,
                            bottom: -2,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(color: _orange, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                              child: const Icon(Icons.pets, size: 13, color: Colors.white),
                            ),
                          ),
                      ]),
                      const SizedBox(height: 5),
                      Text(v.data()['petName'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _ink)),
                    ]),
                  ),
              ]),
          ]),
        ),
      ),
    );
  }

  int _countAt(String key) => widget.all.where((v) => v.data()['at'] == key).length;

  void _openList() {
    final now = DateTime.now();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFFFFDF9),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFDDD2C6), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final s in _wSpots) _tile(ctx, s, now),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tile(BuildContext ctx, _WSpot s, DateTime now) {
    final n = _countAt(s.key);
    final live = widget.liveAt(s.key, now);
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        widget.onOpen(s.key);
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(fit: StackFit.expand, children: [
          Image(
            image: stageImage(_placePhotos[s.key]!),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ColoredBox(color: _placeColors[s.key]!.first),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x99000000)]),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 8,
            child: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
          ),
          if (n > 0)
            Positioned(
              right: 8,
              top: 8,
              child: _chip('$n匹', const Color(0xEEFFFFFF), _orange),
            ),
          if (live) Positioned(left: 8, top: 8, child: _chip('開催中', const Color(0xFFE5484D), Colors.white)),
        ]),
      ),
    );
  }

  Widget _chip(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: fg)),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final top = MediaQuery.of(context).padding.top;
    final bottom = MediaQuery.of(context).padding.bottom;
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      final z = _zoom(size);
      if (_follow) {
        final me = Offset(_mePos.dx * z, _mePos.dy * _wK * z);
        final want = me - Offset(size.width / 2, size.height * .56);
        _cam = _camReady ? Offset.lerp(_cam, want, .12)! : want;
        _camReady = true;
      }
      _clampCam(size, z);
      final card = _cardOf;
      final cardK = card == null ? 0.0 : Curves.easeOutBack.transform(((_t - _cardAt) / .45).clamp(0.0, 1.0));
      return Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => setState(() {
              _follow = false;
              _cam -= d.delta;
            }),
            onTapUp: (d) => _tapAt(d.localPosition, size),
            child: CustomPaint(
              painter: _WorldPainter(this, z, size),
            ),
          ),
        ),
        Positioned.fill(child: IgnorePointer(child: ColoredBox(color: _tintOf(now)))),
        Positioned.fill(child: IgnorePointer(child: _SeasonFx(season: _seasonOf(now)))),
        // 場所の札
        for (final s in [..._wSpots, _wShop]) _label(s, _toScreen(Offset(s.lx, s.ly), z), now),
        // 上のバー
        Positioned(
          left: 12,
          right: 12,
          top: top + 10,
          child: Container(
            height: 52,
            padding: const EdgeInsets.only(left: 18, right: 8),
            decoration: BoxDecoration(
              color: const Color(0xE6FFFFFF),
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x29283C14), blurRadius: 16, offset: Offset(0, 4))],
            ),
            child: Row(children: [
              const Text('どうぶつ公園', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _ink)),
              const Spacer(),
              GestureDetector(
                onTap: _openBook,
                child: Transform.scale(
                  scale: 1 + .25 * math.max(0.0, 1 - (_t - _bookPopAt) / .5),
                  child: Container(
                    height: 36,
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(color: const Color(0xFFF1F6EA), borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      const Icon(Icons.menu_book_rounded, size: 17, color: Color(0xFF4E8A3A)),
                      const SizedBox(width: 5),
                      Text('${_book.length}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF4E8A3A))),
                    ]),
                  ),
                ),
              ),
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: const Color(0xFFFFF3EC), borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  const Icon(Icons.pets, size: 16, color: _orange),
                  const SizedBox(width: 6),
                  Text('${widget.all.length}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _orange)),
                ]),
              ),
            ]),
          ),
        ),
        // 自分のところへ
        Positioned(
          right: 14,
          bottom: bottom + 108,
          child: Material(
            color: const Color(0xEEFFFFFF),
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => _follow = true),
              child: const SizedBox(width: 48, height: 48, child: Icon(Icons.my_location_rounded, color: _ink)),
            ),
          ),
        ),
        // すれちがいのカード
        if (card != null)
          Positioned(
            left: 14,
            right: 14,
            bottom: bottom + 104 - (1 - cardK) * 200,
            child: _meetCard(card),
          ),
        // 場所をえらぶ
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom + 30,
          child: Center(
            child: Material(
              color: _ink,
              borderRadius: BorderRadius.circular(29),
              elevation: 6,
              child: InkWell(
                borderRadius: BorderRadius.circular(29),
                onTap: _openList,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 26, 16),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.place_rounded, color: Color(0xFFFFB199), size: 22),
                    SizedBox(width: 8),
                    Text('場所をえらぶ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Colors.white)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    });
  }

  Widget _meetCard(_Walker w) {
    final d = w.v.data();
    final pet = d['petImage'] as String?;
    final animal = d['animal'] as String?;
    final done = _touched.contains(w.v.id);
    final k = done ? ((_t - _touchAt) / .6).clamp(0.0, 1.0) : 0.0;
    return GestureDetector(
      onTap: () => _openTag(w.v),
      child: Container(
        height: 104,
        padding: const EdgeInsets.only(left: 14, right: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x38000000), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: Row(children: [
          _round(pet, 70, const Color(0xFFF3E9DD)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d['petName'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _ink)),
              const SizedBox(height: 4),
              Row(children: [
                if (animal != null) ...[
                  _chip(animal, const Color(0xFFF1F6EA), const Color(0xFF4E8A3A)),
                  const SizedBox(width: 6),
                ],
                Icon(Icons.pets, size: 13, color: Colors.grey[500]),
                const SizedBox(width: 3),
                Text('すれちがい', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ]),
            ]),
          ),
          // 肉球タッチ
          GestureDetector(
            onTap: () => _touch(w),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                color: done ? const Color(0xFFFFF1EA) : const Color(0xFFFF8A5B),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Stack(alignment: Alignment.center, children: [
                if (done)
                  // 2つの肉球が、まんなかで合わさる
                  ...[
                    Transform.translate(offset: Offset(-14 * (1 - k), -6), child: Transform.rotate(angle: .5, child: const Icon(Icons.pets, size: 26, color: _orange))),
                    Transform.translate(offset: Offset(14 * (1 - k), 6), child: Transform.rotate(angle: -2.6, child: const Icon(Icons.pets, size: 26, color: Color(0xFFE0663D)))),
                  ]
                else
                  const Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.pets, size: 28, color: Colors.white),
                    SizedBox(height: 2),
                    Text('タッチ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
                  ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _round(String? src, double size, Color bg) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 8, offset: Offset(0, 2))],
          image: src == null ? null : DecorationImage(image: stageImage(src), fit: BoxFit.cover),
        ),
        child: src == null ? Icon(Icons.person_rounded, color: Colors.white, size: size * .6) : null,
      );

  Widget _label(_WSpot s, Offset p, DateTime now) {
    final shop = s.key == 'shop';
    final n = shop ? 0 : _countAt(s.key);
    final live = !shop && widget.liveAt(s.key, now);
    return Positioned(
      left: p.dx - 90,
      top: p.dy - (live ? 34 : 15),
      width: 180,
      child: GestureDetector(
        onTap: () => shop ? _shopSoon() : widget.onOpen(s.key),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (live) ...[
            _chip('開催中', const Color(0xFFE5484D), Colors.white),
            const SizedBox(height: 3),
          ],
          Container(
            height: 28,
            padding: EdgeInsets.only(left: 11, right: n > 0 || shop ? 4 : 11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 4, offset: Offset(1, 2))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(s.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _ink)),
              if (n > 0) ...[
                const SizedBox(width: 6),
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Color(0xFFFF7A59), shape: BoxShape.circle),
                  child: Text('$n', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ],
              if (shop) ...[
                const SizedBox(width: 6),
                _chip('準備中', const Color(0xFFE6F4F2), const Color(0xFF2E8A82)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

// ---------- 公園の絵と、歩く人を描く ----------
class _WorldPainter extends CustomPainter {
  _WorldPainter(this.st, this.z, this.size);
  final _ParkWorldState st;
  final double z;
  final Size size;

  @override
  void paint(Canvas c, Size _) {
    final w = st._world;
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF8CC265));
    c.save();
    c.translate(-st._cam.dx, -st._cam.dy);
    c.scale(z, z);
    if (w != null) {
      c.drawImageRect(w, Rect.fromLTWH(0, 0, w.width.toDouble(), w.height.toDouble()),
          const Rect.fromLTWH(0, 0, _wW, _wMapH), Paint()..filterQuality = FilterQuality.medium);
    }
    // 奥から順に
    final items = <(double, VoidCallback)>[];
    for (final x in st._walkers.values) {
      items.add((x.pos.dy, () => _pair(c, x.pos, x.vel, x.walking, x.shirt, x.pant, x.v.data()['ownerImage'] as String?, x.v.data(), x.h, false)));
    }
    final me = st._meV;
    final myData = me?.data() ?? const <String, dynamic>{};
    items.add((st._mePos.dy, () {
      final p = Offset(st._mePos.dx, st._mePos.dy * _wK);
      final r = 22 + math.sin(st._t * 4) * 2;
      final dir = st._meVel.dx >= 0 ? 1.0 : -1.0;
      c.drawOval(Rect.fromCenter(center: p + Offset(dir * 24, 3), width: r * 4.6, height: r * 1.4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xF2FF7A59));
      _pair(c, st._mePos, st._meVel, st._t > st._mePauseUntil && !st._still, const Color(0xFFFF8A65), const Color(0xFF3D4A63), st._myPhoto, myData, 1, true);
      final tri = Path()
        ..moveTo(p.dx - 7, p.dy - 100)
        ..lineTo(p.dx + 7, p.dy - 100)
        ..lineTo(p.dx, p.dy - 91)
        ..close();
      c.drawPath(tri, Paint()..color = const Color(0xFFFF7A59));
    }));
    items.sort((a, b) => a.$1.compareTo(b.$1));
    for (final it in items) {
      it.$2();
    }
    // すれちがった所に、小さな肉球がふわっと出る（タッチすると、もっと出る）
    void paws(double t0, int n, double size) {
      final k = (st._t - t0) / 1.6;
      if (k < 0 || k > 1) return;
      for (var i = 0; i < n; i++) {
        final a = -math.pi / 2 + (i - (n - 1) / 2) * .45;
        final r = 30 + k * 46;
        final p = Offset(st._heartPos.dx, st._heartPos.dy * _wK - 70) + Offset(math.cos(a) * r, math.sin(a) * r * .8);
        _paw(c, p, size * (1 - k * .3), (1 - k).clamp(0.0, 1.0), i.isEven ? const Color(0xFFFF8A5B) : const Color(0xFFFFB199));
      }
    }

    paws(st._heartAt, 3, .9);
    paws(st._touchAt, 6, 1.15);
    c.restore();
  }

  static const _cs = 1.35;

  void _pair(Canvas c, Offset wpos, Offset vel, bool walking, Color shirt, Color pant, String? face,
      Map<String, dynamic> d, int h, bool me) {
    final p = Offset(wpos.dx, wpos.dy * _wK);
    final dir = vel.dx >= 0 ? 1.0 : -1.0;
    final ph = walking ? st._t * 9 + h : 0.0;
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(_cs, _cs);
    final (kind, col) = _petLook(d, h);
    final collar = _pet(c, Offset(dir * 30, 3), dir, ph, kind, col, st._photos.get(d['petImage'] as String?), walking, me);
    final hand = _owner(c, Offset.zero, dir, ph, shirt, pant, st._photos.get(face), walking, me);
    final leash = Path()
      ..moveTo(hand.dx, hand.dy)
      ..quadraticBezierTo((hand.dx + collar.dx) / 2, math.max(hand.dy, collar.dy) + 7, collar.dx, collar.dy);
    c.drawPath(
        leash,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFD9473F));
    c.restore();
  }

  Offset _owner(Canvas c, Offset o, double dir, double ph, Color shirt, Color pant, ui.Image? face, bool walking, bool me) {
    final sw = walking ? math.sin(ph) * 4.5 : 0.0;
    final bob = walking ? (math.sin(ph)).abs() * 1.2 : 0.0;
    final x = o.dx, y = o.dy;
    c.drawOval(Rect.fromCenter(center: Offset(x + 3, y + 1), width: 22, height: 8), Paint()..color = const Color(0x38142808));
    final leg = Paint()
      ..color = pant
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(x - 3, y - 16), Offset(x - 3 + sw, y - 2), leg);
    c.drawLine(Offset(x + 3, y - 16), Offset(x + 3 - sw, y - 2), leg);
    final shoe = Paint()..color = const Color(0xFF3B3632);
    c.drawOval(Rect.fromCenter(center: Offset(x - 2 + sw, y - 1), width: 7.2, height: 4.4), shoe);
    c.drawOval(Rect.fromCenter(center: Offset(x + 4 - sw, y - 1), width: 7.2, height: 4.4), shoe);
    final by = y - bob;
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(x - 9, by - 36, 18, 22), const Radius.circular(7));
    c.drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(Offset(x - 9, 0), Offset(x + 9, 0), [Color.lerp(shirt, Colors.white, .18)!, Color.lerp(shirt, Colors.black, .12)!]));
    final arm = Paint()
      ..color = shirt
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(x - dir * 7, by - 32), Offset(x - dir * 9 - sw * .5, by - 19), arm);
    c.drawLine(Offset(x + dir * 7, by - 32), Offset(x + dir * 15, by - 22), arm);
    c.drawCircle(Offset(x + dir * 16, by - 21), 2.6, Paint()..color = const Color(0xFFF0C7A4));
    _photo(c, face, Offset(x, by - 49), 13, me ? const Color(0xFFFF7A59) : Colors.white, person: true, bg: shirt);
    return Offset(x + dir * 16, by - 21);
  }

  Offset _pet(Canvas c, Offset o, double dir, double ph, String kind, Color col, ui.Image? photo, bool walking, bool me) {
    final dk = Color.lerp(col, Colors.black, .25)!;
    final hop = kind == 'rabbit' && walking ? math.max(0.0, math.sin(ph * 1.2)) * 6 : 0.0;
    final x = o.dx, y = o.dy;
    c.drawOval(Rect.fromCenter(center: Offset(x, y + 1), width: 26, height: 8), Paint()..color = const Color(0x33142808));
    final yy = y - hop;
    if (kind != 'rabbit') {
      final lg = walking ? math.sin(ph * 2) * 3 : 0.0;
      final p = Paint()
        ..color = dk
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      for (final (lx, s) in const [(-8.0, 1.0), (-4.0, -1.0), (5.0, -1.0), (9.0, 1.0)]) {
        c.drawLine(Offset(x + lx * dir, yy - 6), Offset(x + lx * dir + lg * s, yy), p);
      }
    }
    final wag = math.sin(st._t * (walking ? 11 : 20)) * (kind == 'cat' ? .3 : .7);
    final tail = Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = kind == 'cat' ? 3.4 : 4
      ..strokeCap = StrokeCap.round;
    if (kind == 'cat') {
      c.drawPath(
          Path()
            ..moveTo(x - 11 * dir, yy - 11)
            ..quadraticBezierTo(x - 19 * dir, yy - 14, x - (16 - wag * 5) * dir, yy - 24),
          tail);
    } else if (kind == 'rabbit') {
      c.drawCircle(Offset(x - 12 * dir, yy - 10), 4, Paint()..color = Colors.white);
    } else {
      c.drawLine(Offset(x - 11 * dir, yy - 11), Offset(x - (18 - wag * 2) * dir, yy - 19 + wag * 3), tail);
    }
    c.drawOval(
        Rect.fromCenter(center: Offset(x, yy - 10), width: 26, height: 14),
        Paint()..shader = ui.Gradient.linear(Offset(x, yy - 18), Offset(x, yy - 4), [Color.lerp(col, Colors.white, .15)!, dk]));
    final hx = x + 12 * dir, hy = yy - 24;
    final ear = Paint()..color = kind == 'dog' ? dk : col;
    if (kind == 'cat') {
      c.drawPath(
          Path()
            ..moveTo(hx - 9, hy - 6)
            ..lineTo(hx - 7, hy - 17)
            ..lineTo(hx - 1, hy - 9)
            ..close()
            ..moveTo(hx + 1, hy - 9)
            ..lineTo(hx + 7, hy - 17)
            ..lineTo(hx + 9, hy - 6)
            ..close(),
          ear);
    } else if (kind == 'rabbit') {
      c.drawOval(Rect.fromCenter(center: Offset(hx - 4, hy - 16), width: 6.4, height: 18), ear);
      c.drawOval(Rect.fromCenter(center: Offset(hx + 4, hy - 16), width: 6.4, height: 18), ear);
    } else {
      c.drawOval(Rect.fromCenter(center: Offset(hx - 10, hy - 2), width: 6.8, height: 13), ear);
      c.drawOval(Rect.fromCenter(center: Offset(hx + 10, hy - 2), width: 6.8, height: 13), ear);
    }
    _photo(c, photo, Offset(hx, hy), 10.5, me ? const Color(0xFFFF7A59) : Colors.white, bg: col);
    return Offset(x + 6 * dir, yy - 14);
  }

  void _photo(Canvas c, ui.Image? img, Offset ctr, double r, Color ring, {bool person = false, Color bg = Colors.grey}) {
    c.drawCircle(ctr + const Offset(1, 2), r + 2, Paint()..color = const Color(0x2E000000));
    c.drawCircle(ctr, r + 2.2, Paint()..color = ring);
    if (img != null) {
      final s = math.min(img.width, img.height).toDouble();
      final src = Rect.fromLTWH((img.width - s) / 2, (img.height - s) / 2, s, s);
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: ctr, radius: r)));
      c.drawImageRect(img, src, Rect.fromCircle(center: ctr, radius: r), Paint()..filterQuality = FilterQuality.medium);
      c.restore();
    } else {
      c.drawCircle(ctr, r, Paint()..color = Color.lerp(bg, Colors.white, .35)!);
      if (person) {
        final wp = Paint()..color = const Color(0xF2FFFFFF);
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: ctr, radius: r)));
        c.drawCircle(ctr + Offset(0, -r * .22), r * .36, wp);
        c.drawOval(Rect.fromCenter(center: ctr + Offset(0, r * .72), width: r * 1.32, height: r), wp);
        c.restore();
      } else {
        c.drawCircle(ctr, r * .45, Paint()..color = const Color(0xCCFFFFFF));
      }
    }
  }

  void _paw(Canvas c, Offset p, double s, double a, Color col) {
    final paint = Paint()..color = col.withOpacity(a);
    c.save();
    c.translate(p.dx, p.dy);
    c.scale(s, s);
    c.drawOval(Rect.fromCenter(center: const Offset(0, 4), width: 14, height: 11), paint);
    for (final o in const [Offset(-8, -4), Offset(-3, -9), Offset(3, -9), Offset(8, -4)]) {
      c.drawOval(Rect.fromCenter(center: o, width: 5.4, height: 6.4), paint);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _WorldPainter old) => true;
}
