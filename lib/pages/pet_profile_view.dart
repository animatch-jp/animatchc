// プロフィールの作り直し（11/29 社長「ペットのアプリなんだからプロフィールももっと可愛く」／12/1「使いたくなる見え方」／
// 12/2「前にあった機能で忘れてるものは入れて」／12/9「文字が多すぎる。絵で分かるように」）
//  ・主役は「うちの子」。いちばん上に写真を大きく。2匹以上なら、上の顔を押して切りかえ
//  ・きょうの気分（押すと写真の上に出る。ほかの人にも見える）
//  ・自分だけ：記録帳・写真・迷子のときの3つの入口
//  ・うちの子のこと（家族になった日・好きなこと・苦手なこと・とくい技）。空いているところは「＋」
//  ・さんぽ道：参加したイベントが立て札になって並ぶ（12/7 社長の「イ」）。いちばん下は次のイベント
//  ・飼い主のこと（ひとこと・好きなこと・よく行く場所・年代）
//  ・ほかの人から見たとき：自分だけのものは出さない。かわりに通報・ブロック
// 見本：?preview=profile（テスト用のページだけ）
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/content_filter.dart';
import 'event_stage.dart';
import 'hiroba_data.dart';

const _ink = Color(0xFF3D2B1F);
const _accent = Color(0xFFE8845A);
const _deep = Color(0xFFC4673F);
const _cream = Color(0xFFFFF8F5);
const _line = Color(0xFFF3E6DD);

class ProfilePet {
  ProfilePet({
    required this.id,
    required this.name,
    this.type = '',
    this.age = '',
    this.imageUrl,
    this.mood = '',
    this.moodDay = '',
    this.likes = '',
    this.dislikes = '',
    this.trick = '',
    this.homeDay = '',
    this.birthday = '',
    this.photos = const [],
  });
  final String id;
  String name, type, age;
  String? imageUrl;
  String mood, moodDay; // きょうの気分と、その日（dayKey）
  String likes, dislikes, trick, homeDay; // 家族になった日（例：2021年6月）
  String birthday; // MM-DD
  List<String> photos; // 自慢の写真

  factory ProfilePet.fromMap(String id, Map<String, dynamic> d) {
    String s(String k) => (d[k] ?? '').toString();
    return ProfilePet(
      id: id,
      name: s('name'),
      type: s('type'),
      age: s('age'),
      imageUrl: s('imageUrl').isEmpty ? null : s('imageUrl'),
      mood: s('mood'),
      moodDay: s('moodDay'),
      likes: s('likes'),
      dislikes: s('dislikes'),
      trick: s('trick'),
      homeDay: s('homeDay'),
      birthday: s('birthday'),
    );
  }

  bool get moodToday => mood.isNotEmpty && moodDay == dayKey(DateTime.now());

  // 誕生日まで、あと何日（入っていなければ null）
  int? get daysToBirthday {
    final p = birthday.split('-');
    if (p.length != 2) return null;
    final m = int.tryParse(p[0]), d = int.tryParse(p[1]);
    if (m == null || d == null || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var next = DateTime(now.year, m, d);
    if (next.isBefore(today)) next = DateTime(now.year + 1, m, d);
    return next.difference(today).inDays;
  }
}

class ProfileStop {
  const ProfileStop({required this.name, required this.at, this.room = ''});
  final String name;
  final DateTime at;
  final String room;
}

class ProfileOwner {
  const ProfileOwner({
    this.name = '',
    this.ageGroup = '',
    this.photo,
    this.motto = '',
    this.interests = const [],
    this.spots = const [],
  });
  final String name, ageGroup, motto;
  final String? photo;
  final List<String> interests, spots;
}

const moodChoices = [
  ('ごきげん', 'ごきげんな日', Icons.wb_sunny_rounded),
  ('ねむい', 'ねむい日', Icons.bedtime_rounded),
  ('あまえたい', 'あまえたい日', Icons.favorite_rounded),
  ('おさんぽ待ち', 'おさんぽ待ちの日', Icons.directions_walk_rounded),
];

class PetProfileView extends StatefulWidget {
  const PetProfileView({
    super.key,
    required this.pets,
    required this.owner,
    required this.stops,
    required this.isMine,
    this.badgeCount = 0,
    this.onMood,
    this.onSaveFacts,
    this.onAddPet,
    this.onEditPet,
    this.onEditOwner,
    this.onRecords,
    this.onPhotos,
    this.onLost,
    this.onBadges,
    this.onReport,
    this.onBlock,
  });
  final List<ProfilePet> pets;
  final ProfileOwner owner;
  final List<ProfileStop> stops; // 参加したイベント（古い順）
  final bool isMine;
  final int badgeCount;
  final Future<void> Function(ProfilePet pet, String mood)? onMood;
  final Future<void> Function(ProfilePet pet, Map<String, String> facts)? onSaveFacts;
  final VoidCallback? onAddPet;
  final void Function(ProfilePet pet)? onEditPet;
  final VoidCallback? onEditOwner;
  final void Function(ProfilePet pet)? onRecords;
  final void Function(ProfilePet pet)? onPhotos;
  final void Function(ProfilePet pet)? onLost;
  final VoidCallback? onBadges;
  final VoidCallback? onReport;
  final VoidCallback? onBlock;

  @override
  State<PetProfileView> createState() => _PetProfileViewState();
}

class _PetProfileViewState extends State<PetProfileView> {
  int _i = 0;
  int _moodPop = 0;

  ProfilePet? get _pet => widget.pets.isEmpty ? null : widget.pets[_i.clamp(0, widget.pets.length - 1)];

  @override
  Widget build(BuildContext context) {
    final pet = _pet;
    if (pet == null) return _noPet();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hero(pet),
      _nameRow(pet),
      if (widget.isMine) _moodCard(pet),
      if (widget.isMine) _tiles(pet),
      _facts(pet),
      if (pet.photos.isNotEmpty) _photos(pet),
      _trail(pet),
      _ownerCard(),
      if (!widget.isMine && (widget.onReport != null || widget.onBlock != null)) _safety(),
    ]);
  }

  // ---------- うちの子がいないとき ----------

  Widget _noPet() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _line)),
      child: Column(children: [
        Icon(Icons.pets, size: 56, color: _accent.withValues(alpha: .6)),
        const SizedBox(height: 10),
        Text(widget.isMine ? 'うちの子を登録' : 'まだ、うちの子はいません',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _ink)),
        if (widget.isMine && widget.onAddPet != null) ...[
          const SizedBox(height: 14),
          _pill('登録する', Icons.add_rounded, widget.onAddPet!, filled: true),
        ],
      ]),
    );
  }

  // ---------- 写真（主役） ----------

  Widget _hero(ProfilePet pet) {
    final img = pet.imageUrl;
    return AspectRatio(
      aspectRatio: 390 / 400,
      child: Stack(fit: StackFit.expand, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: img == null
              ? Container(
                  key: const ValueKey('noimg'),
                  color: const Color(0xFFFFE9DD),
                  child: Icon(Icons.pets, size: 96, color: _accent.withValues(alpha: .5)),
                )
              : Image(
                  key: ValueKey(img),
                  image: stageImage(img),
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, .1),
                  errorBuilder: (_, __, ___) => Container(color: const Color(0xFFFFE9DD)),
                ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .22, .7, 1],
              colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0x55000000)],
            ),
          ),
        ),
        // 2匹以上：上の顔を押して切りかえ
        if (widget.pets.length > 1 || (widget.isMine && widget.onAddPet != null))
          Positioned(
            left: 12,
            top: 12,
            right: 64,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var k = 0; k < widget.pets.length; k++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _petChip(widget.pets[k], k == _i, () => setState(() => _i = k)),
                  ),
                if (widget.isMine && widget.onAddPet != null)
                  _roundBtn(Icons.add_rounded, widget.onAddPet!, '追加'),
              ]),
            ),
          ),
        if (widget.isMine && widget.onEditPet != null)
          Positioned(right: 12, top: 12, child: _roundBtn(Icons.edit_rounded, () => widget.onEditPet!(pet), '編集')),
        if (pet.moodToday)
          Positioned(
            left: 14,
            bottom: 14,
            child: TweenAnimationBuilder<double>(
              key: ValueKey('mood$_moodPop${pet.id}'),
              tween: Tween(begin: .6, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, alignment: Alignment.bottomLeft, child: child),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xB82B2522), borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_moodIcon(pet.mood), size: 18, color: Colors.white),
                  const SizedBox(width: 6),
                  Text('きょうは ${_moodLong(pet.mood)}',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _petChip(ProfilePet p, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
        decoration: BoxDecoration(
          color: on ? Colors.white : Colors.white.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: on ? _accent : Colors.transparent, width: 2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFFFFE9DD),
            backgroundImage: p.imageUrl == null ? null : stageImage(p.imageUrl!),
            child: p.imageUrl == null ? const Icon(Icons.pets, size: 16, color: _accent) : null,
          ),
          const SizedBox(width: 6),
          Text(p.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: on ? _ink : Colors.grey[700])),
        ]),
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap, String tip) => Tooltip(
        message: tip,
        child: Material(
          color: Colors.white.withValues(alpha: .92),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, color: const Color(0xFF6B5B50), size: 22)),
          ),
        ),
      );

  // ---------- 名前と誕生日 ----------

  Widget _nameRow(ProfilePet pet) {
    final sub = [pet.type, if (pet.age.isNotEmpty) (int.tryParse(pet.age) != null ? '${pet.age}さい' : pet.age)]
        .where((s) => s.isNotEmpty)
        .join(' ／ ');
    final days = pet.daysToBirthday;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pet.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: _ink, height: 1.1)),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(sub, style: const TextStyle(fontSize: 14, color: Color(0xFF7A6A60))),
              ),
          ]),
        ),
        if (days != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFFFF0C9), borderRadius: BorderRadius.circular(16)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cake_rounded, size: 22, color: _deep),
              const SizedBox(width: 6),
              if (days == 0)
                const Text('きょう！', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _deep))
              else ...[
                const Text('あと', style: TextStyle(fontSize: 11, color: Color(0xFF7A4A00), fontWeight: FontWeight.w700)),
                Text('$days', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: _deep, height: 1)),
                const Text('日', style: TextStyle(fontSize: 11, color: Color(0xFF7A4A00), fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
      ]),
    );
  }

  // ---------- きょうの気分（自分だけが押せる） ----------

  Widget _moodCard(ProfilePet pet) {
    return _card(
      title: 'きょうの ${pet.name}',
      child: Row(children: [
        for (var k = 0; k < moodChoices.length; k++) ...[
          if (k > 0) const SizedBox(width: 6),
          Expanded(child: _moodBtn(pet, moodChoices[k])),
        ],
      ]),
    );
  }

  Widget _moodBtn(ProfilePet pet, (String, String, IconData) m) {
    final on = pet.moodToday && pet.mood == m.$1;
    return GestureDetector(
      onTap: () async {
        setState(() {
          pet.mood = m.$1;
          pet.moodDay = dayKey(DateTime.now());
          _moodPop++;
        });
        await widget.onMood?.call(pet, m.$1);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 64,
        decoration: BoxDecoration(color: on ? _accent : const Color(0xFFFFF4EE), borderRadius: BorderRadius.circular(14)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(m.$3, size: 22, color: on ? Colors.white : _deep),
          const SizedBox(height: 3),
          Text(m.$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: on ? Colors.white : const Color(0xFF6B5B50))),
        ]),
      ),
    );
  }

  // ---------- 自分だけの入口（記録帳・写真・迷子のとき） ----------

  Widget _tiles(ProfilePet pet) {
    Widget t(IconData i, String label, Color c, VoidCallback? onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              height: 76,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(11)),
                  child: Icon(i, size: 21, color: c),
                ),
                const SizedBox(height: 5),
                Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _ink)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(children: [
        t(Icons.monitor_weight_rounded, '記録帳', const Color(0xFF2D6A4F), widget.onRecords == null ? null : () => widget.onRecords!(pet)),
        const SizedBox(width: 8),
        t(Icons.photo_library_rounded, '写真', _accent, widget.onPhotos == null ? null : () => widget.onPhotos!(pet)),
        const SizedBox(width: 8),
        t(Icons.campaign_rounded, '迷子のとき', const Color(0xFFB8443A), widget.onLost == null ? null : () => widget.onLost!(pet)),
      ]),
    );
  }

  // ---------- うちの子のこと ----------

  Widget _facts(ProfilePet pet) {
    final items = <(String, String, IconData, String)>[
      ('家族になった日', pet.homeDay, Icons.home_rounded, 'homeDay'),
      ('好きなこと', pet.likes, Icons.favorite_rounded, 'likes'),
      ('苦手なこと', pet.dislikes, Icons.do_not_disturb_on_rounded, 'dislikes'),
      ('とくい技', pet.trick, Icons.star_rounded, 'trick'),
    ];
    final shown = widget.isMine ? items : items.where((e) => e.$2.isNotEmpty).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final e in shown) SizedBox(width: w, child: _fact(pet, e)),
        ]);
      }),
    );
  }

  Widget _fact(ProfilePet pet, (String, String, IconData, String) e) {
    final empty = e.$2.isEmpty;
    return GestureDetector(
      onTap: widget.isMine ? () => _editFacts(pet) : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: empty ? const Color(0xFFFFFBF8) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: empty ? const Color(0xFFE8C4AE) : _line, width: empty ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(e.$3, size: 15, color: const Color(0xFF8E7F75)),
            const SizedBox(width: 4),
            Text(e.$1, style: const TextStyle(fontSize: 12, color: Color(0xFF8E7F75))),
          ]),
          const SizedBox(height: 4),
          Text(empty ? '＋ 入れる' : e.$2,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: empty ? _deep : _ink, height: 1.35)),
        ]),
      ),
    );
  }

  Future<void> _editFacts(ProfilePet pet) async {
    final res = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cream,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _FactsSheet(pet: pet),
    );
    if (res == null || !mounted) return;
    setState(() {
      pet.homeDay = res['homeDay'] ?? pet.homeDay;
      pet.likes = res['likes'] ?? pet.likes;
      pet.dislikes = res['dislikes'] ?? pet.dislikes;
      pet.trick = res['trick'] ?? pet.trick;
      pet.birthday = res['birthday'] ?? pet.birthday;
    });
    await widget.onSaveFacts?.call(pet, res);
  }

  // ---------- 自慢の写真 ----------

  Widget _photos(ProfilePet pet) {
    final list = pet.photos.take(6).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.photo_library_rounded, size: 18, color: _accent),
          const SizedBox(width: 6),
          Text('${pet.photos.length}枚', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _ink)),
        ]),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final u in list)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image(image: stageImage(u), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: _line)),
              ),
          ],
        ),
      ]),
    );
  }

  // ---------- さんぽ道（参加したイベントの立て札） ----------

  Widget _trail(ProfilePet pet) {
    final now = DateTime.now();
    final stops = <(String, String, String)>[
      if (pet.homeDay.isNotEmpty) (pet.homeDay, '家族になった日', 'home'),
      for (final s in widget.stops) ('${s.at.year}.${s.at.month}.${s.at.day}', s.name, s.room),
    ];
    final next = upcomingOnlineEvents(now);
    final upcoming = next.isEmpty ? null : next.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.signpost_rounded, size: 22, color: Color(0xFF6B4E2E)),
          const SizedBox(width: 6),
          Text('${pet.name}のさんぽ道', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _ink)),
          const Spacer(),
          if (widget.stops.isNotEmpty)
            Text('立て札 ${widget.stops.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF6B4E2E))),
        ]),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFDDEBC8), Color(0xFFC9DDB0)],
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: CustomPaint(
            painter: _PathPainter(count: stops.length + (upcoming == null ? 0 : 1)),
            child: Column(children: [
              for (var k = 0; k < stops.length; k++) _signpost(stops[k], k, k == stops.length - 1 && upcoming == null),
              if (upcoming != null) _nextPost(upcoming, stops.length),
              if (stops.isEmpty && upcoming == null)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Icon(Icons.directions_walk_rounded, size: 40, color: Color(0xFF6B4E2E)),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _signpost((String, String, String) s, int k, bool last) {
    final left = k.isEven;
    final c = _stampColor(s.$3);
    final post = Container(
      width: 210,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF8),
        borderRadius: BorderRadius.circular(14),
        border: last ? Border.all(color: _accent, width: 2) : null,
        boxShadow: const [BoxShadow(color: Color(0x40283C14), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Row(children: [
        CustomPaint(size: const Size(46, 46), painter: _StampPainter(color: c, rot: left ? -.06 : .07)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF7C6A5A))),
            Text(s.$2,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _ink, height: 1.3)),
          ]),
        ),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Align(alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: post),
    );
  }

  Widget _nextPost(OnlineEvent ev, int k) {
    final left = k.isEven;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Align(
        alignment: left ? Alignment.centerLeft : Alignment.centerRight,
        child: Container(
          width: 210,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xB8FFFDF8),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFA86D41), width: 1.5),
          ),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFA86D41), width: 2),
              ),
              child: const Icon(Icons.add_rounded, color: Color(0xFFA86D41)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('つぎ ${ev.start.month}/${ev.start.day}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF7C6A5A))),
                Text(ev.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF6B4E2E), height: 1.3)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Color _stampColor(String room) {
    if (room == 'home') return const Color(0xFFC4673F);
    if (room.startsWith('fes')) return const Color(0xFF3E6A8A);
    return switch (room) {
      'photo' => const Color(0xFFB8443A),
      'talk' => const Color(0xFF7A4A9A),
      _ => const Color(0xFF4F7A4A),
    };
  }

  // ---------- 飼い主のこと ----------

  Widget _ownerCard() {
    final o = widget.owner;
    return _card(
      title: '飼い主',
      trailing: widget.isMine && widget.onEditOwner != null
          ? GestureDetector(
              onTap: widget.onEditOwner,
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.edit_rounded, size: 20, color: Color(0xFF8E7F75)),
              ),
            )
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: const Color(0xFFFFE9DD),
            backgroundImage: o.photo == null || o.photo!.isEmpty ? null : stageImage(o.photo!),
            child: o.photo == null || o.photo!.isEmpty
                ? Text(o.name.isEmpty ? '?' : o.name.characters.first,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _accent))
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _ink)),
              if (o.ageGroup.isNotEmpty) Text(o.ageGroup, style: const TextStyle(fontSize: 12, color: Color(0xFF8E7F75))),
            ]),
          ),
        ]),
        if (o.motto.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: _accent.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
            child: Text(o.motto, style: const TextStyle(fontSize: 14, color: _ink, height: 1.4)),
          ),
        ],
        if (o.interests.isNotEmpty) ...[
          const SizedBox(height: 10),
          _chips(Icons.favorite_rounded, o.interests, _accent),
        ],
        if (o.spots.isNotEmpty) ...[
          const SizedBox(height: 8),
          _chips(Icons.place_rounded, o.spots, const Color(0xFF2D6A4F)),
        ],
        if (widget.isMine && widget.onBadges != null) ...[
          const SizedBox(height: 12),
          GestureDetector(
            onTap: widget.onBadges,
            child: Row(children: [
              const Icon(Icons.workspace_premium_rounded, size: 20, color: Color(0xFFB8860B)),
              const SizedBox(width: 6),
              Text('バッジ ${widget.badgeCount}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _ink)),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF8E7F75)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _chips(IconData icon, List<String> items, Color c) => Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(icon, size: 16, color: c),
          for (final s in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
              child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c)),
            ),
        ],
      );

  // ---------- ほかの人から見たとき：通報・ブロック ----------

  Widget _safety() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          if (widget.onBlock != null)
            Expanded(child: _pill('ブロック', Icons.block_rounded, widget.onBlock!)),
          if (widget.onBlock != null && widget.onReport != null) const SizedBox(width: 8),
          if (widget.onReport != null)
            Expanded(child: _pill('通報', Icons.flag_rounded, widget.onReport!, color: const Color(0xFFB8443A))),
        ]),
      );

  // ---------- 部品 ----------

  Widget _card({required String title, required Widget child, Widget? trailing}) => Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _ink))),
            if (trailing != null) trailing,
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );

  Widget _pill(String label, IconData icon, VoidCallback onTap, {bool filled = false, Color color = _accent}) => SizedBox(
        height: 48,
        child: filled
            ? FilledButton.icon(
                onPressed: onTap,
                style: FilledButton.styleFrom(backgroundColor: color, shape: const StadiumBorder()),
                icon: Icon(icon),
                label: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              )
            : OutlinedButton.icon(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  side: BorderSide(color: color.withValues(alpha: .5)),
                  shape: const StadiumBorder(),
                ),
                icon: Icon(icon, size: 18),
                label: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
      );

  IconData _moodIcon(String m) {
    for (final c in moodChoices) {
      if (c.$1 == m) return c.$3;
    }
    return Icons.pets;
  }

  String _moodLong(String m) {
    for (final c in moodChoices) {
      if (c.$1 == m) return c.$2;
    }
    return m;
  }
}

// 道（点線の足あと）
class _PathPainter extends CustomPainter {
  _PathPainter({required this.count});
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;
    final p = Path()..moveTo(size.width / 2, 0);
    final seg = size.height / math.max(1, count);
    for (var k = 0; k < count; k++) {
      final y0 = seg * k, y1 = seg * (k + 1);
      final dx = k.isEven ? size.width * .78 : size.width * .22;
      p.cubicTo(dx, y0 + seg * .2, dx, y1 - seg * .2, size.width / 2, y1);
    }
    canvas.drawPath(
      p,
      Paint()
        ..color = const Color(0xFFE9D8B4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round,
    );
    // 足あと
    final paw = Paint()..color = const Color(0x886B4E2E);
    for (final m in p.computeMetrics()) {
      for (double d = 20; d < m.length; d += 34) {
        final t = m.getTangentForOffset(d);
        if (t == null) continue;
        final side = ((d / 34).floor().isEven ? 5.0 : -5.0);
        final n = Offset(-t.vector.dy, t.vector.dx) * side;
        final c = t.position + n;
        canvas.drawCircle(c, 2.6, paw);
        canvas.drawCircle(c + t.vector * 4.2 + Offset(-t.vector.dy, t.vector.dx) * 2.2, 1.1, paw);
        canvas.drawCircle(c + t.vector * 4.6, 1.1, paw);
        canvas.drawCircle(c + t.vector * 4.2 - Offset(-t.vector.dy, t.vector.dx) * 2.2, 1.1, paw);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PathPainter old) => old.count != count;
}

// 立て札の判子（丸い2重の線と、足あと）
class _StampPainter extends CustomPainter {
  _StampPainter({required this.color, this.rot = 0});
  final Color color;
  final double rot;

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    final line = Paint()
      ..color = color.withValues(alpha: .88)
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset.zero, s.width * .46, line..strokeWidth = 2.6);
    canvas.drawCircle(Offset.zero, s.width * .38, line..strokeWidth = 1);
    final fill = Paint()..color = color.withValues(alpha: .88);
    final r = s.width;
    canvas.drawOval(Rect.fromCenter(center: Offset(0, r * .07), width: r * .26, height: r * .22), fill);
    canvas.drawCircle(Offset(-r * .15, -r * .09), r * .055, fill);
    canvas.drawCircle(Offset(-r * .05, -r * .16), r * .055, fill);
    canvas.drawCircle(Offset(r * .05, -r * .16), r * .055, fill);
    canvas.drawCircle(Offset(r * .15, -r * .09), r * .055, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StampPainter old) => old.color != color || old.rot != rot;
}

// うちの子のことを入れる
class _FactsSheet extends StatefulWidget {
  const _FactsSheet({required this.pet});
  final ProfilePet pet;

  @override
  State<_FactsSheet> createState() => _FactsSheetState();
}

class _FactsSheetState extends State<_FactsSheet> {
  late final _home = TextEditingController(text: widget.pet.homeDay);
  late final _likes = TextEditingController(text: widget.pet.likes);
  late final _dislikes = TextEditingController(text: widget.pet.dislikes);
  late final _trick = TextEditingController(text: widget.pet.trick);
  int? _bm, _bd;

  @override
  void initState() {
    super.initState();
    final p = widget.pet.birthday.split('-');
    if (p.length == 2) {
      _bm = int.tryParse(p[0]);
      _bd = int.tryParse(p[1]);
    }
  }

  @override
  void dispose() {
    _home.dispose();
    _likes.dispose();
    _dislikes.dispose();
    _trick.dispose();
    super.dispose();
  }

  Widget _field(String label, IconData icon, TextEditingController c, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          maxLength: 20,
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: _deep),
            labelText: label,
            hintText: hint,
            counterText: '',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _line)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.pet.name}のこと', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _ink)),
          const SizedBox(height: 14),
          _field('家族になった日', Icons.home_rounded, _home, '2021年6月'),
          _field('好きなこと', Icons.favorite_rounded, _likes, '日なたぼっこ'),
          _field('苦手なこと', Icons.do_not_disturb_on_rounded, _dislikes, '掃除機の音'),
          _field('とくい技', Icons.star_rounded, _trick, 'お手'),
          Row(children: [
            const Icon(Icons.cake_rounded, color: _deep),
            const SizedBox(width: 8),
            const Text('誕生日', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
            const Spacer(),
            DropdownButton<int>(
              value: _bm,
              hint: const Text('月'),
              items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text('$m月'))],
              onChanged: (v) => setState(() => _bm = v),
            ),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _bd,
              hint: const Text('日'),
              items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d日'))],
              onChanged: (v) => setState(() => _bd = v),
            ),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _accent, shape: const StadiumBorder()),
              onPressed: () {
                final texts = [_home.text, _likes.text, _dislikes.text, _trick.text];
                if (ContentFilter.blocked(context, texts)) return;
                Navigator.pop(context, {
                  'homeDay': _home.text.trim(),
                  'likes': _likes.text.trim(),
                  'dislikes': _dislikes.text.trim(),
                  'trick': _trick.text.trim(),
                  'birthday': _bm != null && _bd != null
                      ? '${_bm.toString().padLeft(2, '0')}-${_bd.toString().padLeft(2, '0')}'
                      : widget.pet.birthday,
                });
              },
              child: const Text('保存', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------- テスト用のページ（?preview=profile） ----------

class ProfilePreviewPage extends StatefulWidget {
  const ProfilePreviewPage({super.key});

  @override
  State<ProfilePreviewPage> createState() => _ProfilePreviewPageState();
}

class _ProfilePreviewPageState extends State<ProfilePreviewPage> {
  bool _other = false;
  static const _pv = 'assets/photos/';
  late final _pets = [
    ProfilePet(
      id: 'a',
      name: 'むぎ',
      type: '猫',
      age: '5',
      imageUrl: '${_pv}pet_d.jpg',
      mood: 'ねむい',
      moodDay: dayKey(DateTime.now()),
      likes: '日なたぼっこ',
      dislikes: '掃除機の音',
      homeDay: '2021年6月',
      birthday: _soonBirthday(),
      photos: ['${_pv}pet_d.jpg', '${_pv}pet_b.jpg', '${_pv}pet_f.jpg', '${_pv}pet_e.jpg'],
    ),
    ProfilePet(id: 'b', name: 'こてつ', type: '犬', age: '3', imageUrl: '${_pv}pet_a.jpg', trick: 'お手'),
  ];

  static String _soonBirthday() {
    final d = DateTime.now().add(const Duration(days: 12));
    return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  List<ProfileStop> get _stops {
    final now = DateTime.now();
    return [
      ProfileStop(name: 'みんなでチャレンジ', at: now.subtract(const Duration(days: 80)), room: 'challenge'),
      ProfileStop(name: '秋まつり', at: now.subtract(const Duration(days: 44)), room: 'fes_autumn'),
      ProfileStop(name: '写真大会', at: now.subtract(const Duration(days: 23)), room: 'photo'),
      ProfileStop(name: '水曜の話しあい会', at: now.subtract(const Duration(days: 6)), room: 'talk'),
    ];
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        backgroundColor: _other ? const Color(0xFF2D6A4F) : _cream,
        foregroundColor: _other ? Colors.white : _ink,
        title: Text(_other ? 'ほかの人からの見え方' : 'マイページ', style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => _other = !_other),
            icon: Icon(_other ? Icons.arrow_back_rounded : Icons.visibility_rounded, color: _other ? Colors.white : _deep),
            label: Text(_other ? 'もどる' : 'ほかの人から', style: TextStyle(color: _other ? Colors.white : _deep, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: PetProfileView(
          key: ValueKey(_other),
          pets: _pets,
          isMine: !_other,
          stops: _stops,
          badgeCount: 6,
          owner: const ProfileOwner(
            name: 'あや',
            ageGroup: '30代',
            motto: '猫2匹と暮らしています。公園でよくお散歩しています',
            interests: ['写真', 'お散歩', '手作りおやつ'],
            spots: ['近所の公園', '川ぞいの道'],
          ),
          onMood: (p, m) async {},
          onSaveFacts: (p, f) async => _snack('保存しました（見本）'),
          onAddPet: () => _snack('うちの子を追加（見本）'),
          onEditPet: (p) => _snack('${p.name}を編集（見本）'),
          onEditOwner: () => _snack('飼い主を編集（見本）'),
          onRecords: (p) => _snack('${p.name}の記録帳（見本）'),
          onPhotos: (p) => _snack('${p.name}の写真（見本）'),
          onLost: (p) => _snack('迷子のお知らせを作る（見本）'),
          onBadges: () => _snack('バッジ（見本）'),
          onReport: () => _snack('通報（見本）'),
          onBlock: () => _snack('ブロック（見本）'),
        ),
      ),
    );
  }
}
