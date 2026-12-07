// イベントの部屋（アプリの中のイベント・どうぶつ別の部屋）：ひとこと・写真・スタンプで参加する場所
// ・入っても、だれにも知らされない（見るだけでもよい）
// ・書いた人のペットの写真と飼い主の名前を出す。押すと、プロフィール（名前・ひとこと・ペット）だけ見られる（ここから 1対1 のメッセージは送れない）
// ・いちばん上にイベントのカードを大きく出す（11/25 社長「メインのイベントを大きく、真ん中に」）
// ・長押しで「通報」「この人をブロック」。自分の投稿は「消す」
import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/blocked_users.dart';
import '../services/cloudinary_service.dart';
import '../services/content_filter.dart';
import '../widgets/motion.dart';
import 'event_extras.dart';
import 'event_stage.dart';
import 'event_talk_page.dart';
import 'hiroba_data.dart';
import 'report_page.dart';

const _brown = Color(0xFF3D2B1F);

class HirobaRoomPage extends StatefulWidget {
  final HirobaRoom room;
  // テスト用のページだけ：ログインなしで、見本のデータで見せる
  final bool preview;
  final OnlineEvent? previewEvent;
  const HirobaRoomPage({super.key, required this.room, this.preview = false, this.previewEvent});

  @override
  State<HirobaRoomPage> createState() => _HirobaRoomPageState();
}

class _HirobaRoomPageState extends State<HirobaRoomPage> {
  static bool _celebrated = false; // はじめて書いたときのお祝いは、1回だけ
  static DateTime? _lastPost; // 続けて送りすぎないように

  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _hideName = false;
  bool _sending = false;
  bool _uploading = false;
  String? _imageUrl; // これから送る写真
  String _myName = '名無しさん';

  HirobaRoom get room => widget.room;
  String? get _me => FirebaseAuth.instance.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance
      .collection('hiroba')
      .doc(room.id)
      .collection('hirobaPosts');

  @override
  void initState() {
    super.initState();
    BlockedUsers.instance.ensureListening();
    // 部屋を開くたびに、イベントのカードと参加している子は、ふわっと出す
    _Appear.shown.removeWhere((k) => k.startsWith('hero_') || k.startsWith('face_'));
    if (widget.preview) {
      _initPreview();
      _startDemo();
      return;
    }
    _loadName();
    _initExtras();
  }

  Future<void> _loadName() async {
    final me = _me;
    if (me == null) return;
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(me).get();
      final n = d.data()?['name'];
      if (n is String && n.isNotEmpty && mounted) setState(() => _myName = n);
    } catch (_) {}
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _evtSub?.cancel();
    _demoTimer?.cancel();
    _countTimer?.cancel();
    _stage.dispose();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _snack(String m, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), backgroundColor: color));
  }

  Future<bool> _send(String raw) async {
    final text = raw.trim();
    final me = _me;
    final image = _imageUrl;
    if (widget.preview && (text.isNotEmpty || image != null)) {
      setState(() {
        _previewMine.insert(0, _PostItem('mine${_previewMine.length}', {
          'uid': 'me',
          'name': 'あなた',
          'text': text,
          'reactions': <String, dynamic>{},
          if (image != null) 'imageUrl': image,
        }));
        _previewJoined = true;
        _ctrl.clear();
        _imageUrl = null;
      });
      showHappyBurst(context, message: 'イベントに参加しました！', sub: 'うちの子が公園を歩きはじめました', emoji: room.emoji, color: room.colors.last);
      return true;
    }
    if ((text.isEmpty && image == null) || me == null || _sending) return false;
    if (!_isOpen) {
      _snack(_closedText);
      return false;
    }
    if (text.runes.length > 140) {
      _snack('140文字までです。少し短くしてください');
      return false;
    }
    final last = _lastPost;
    if (last != null && DateTime.now().difference(last).inSeconds < 8) {
      _snack('少しだけ時間をあけてから送ってください');
      return false;
    }
    if (text.isNotEmpty && ContentFilter.blocked(context, [text])) return false;
    setState(() => _sending = true);
    try {
      await _col.add({
        'uid': me,
        'name': _hideName ? hiddenName : _myName,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
        'reactions': <String, dynamic>{},
        if (room.span != null) 'span': room.span,
        if (image != null) 'imageUrl': image,
      });
      _lastPost = DateTime.now();
      evtJoin(room);
      _justJoined = true;
      _ctrl.clear();
      _imageUrl = null;
      _focus.unfocus();
      if (!_celebrated && mounted) {
        _celebrated = true;
        showHappyBurst(context,
            message: 'イベントに参加しました！', sub: 'うちの子が公園を歩きはじめました', emoji: room.emoji, color: room.colors.last);
      }
      return true;
    } catch (e) {
      debugPrint('ひろばの投稿のエラー: $e');
      _snack('送れませんでした。電波のよいところで、もう一度ためしてください', color: Colors.red);
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool get _isOpen {
    final now = DateTime.now();
    final o = room.opensAt, c = room.closesAt;
    if (o != null && now.isBefore(o)) return false;
    if (c != null && !now.isBefore(c)) return false;
    return true;
  }

  String get _closedText {
    final o = room.opensAt, c = room.closesAt;
    if (o != null && DateTime.now().isBefore(o)) {
      return '${whenText(o)}に開きます。それまでは読むだけです';
    }
    if (c != null) return 'この会は終わりました。読むことはできます';
    return 'いまは書きこめません';
  }

  Future<void> _pickImage() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    final url = await CloudinaryService.pickAndUploadImage();
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (url != null) _imageUrl = url;
    });
    if (url == null) _snack('写真を入れられませんでした。もう一度ためしてください');
  }

  Future<void> _toggleReaction(String postId, String key, bool mine) async {
    if (widget.preview) {
      final r = _postById[postId]?['reactions'];
      if (r is Map) {
        final list = List<dynamic>.from((r[key] as List?) ?? const []);
        if (mine) {
          list.remove('me');
        } else {
          list.add('me');
        }
        setState(() => r[key] = list.whereType<String>().toList());
      }
      return;
    }
    final me = _me;
    if (me == null) return;
    try {
      await _col.doc(postId).update({
        FieldPath(['reactions', key]):
            mine ? FieldValue.arrayRemove([me]) : FieldValue.arrayUnion([me]),
      });
    } catch (e) {
      debugPrint('ひろばのリアクションのエラー: $e');
      _snack('スタンプを押せませんでした');
    }
  }

  void _pickReaction(String postId, Map<String, dynamic> reactions) {
    final me = _me;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('スタンプをえらぶ', style: TextStyle(fontWeight: FontWeight.bold, color: _brown)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: hirobaReactions.map((r) {
                final mine = ((reactions[r.$1] as List?) ?? const []).contains(me);
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.pop(sheet);
                    _toggleReaction(postId, r.$1, mine);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: mine ? room.colors.first.withValues(alpha: 0.18) : null,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(children: [
                      Text(r.$2, style: const TextStyle(fontSize: 30)),
                      const SizedBox(height: 2),
                      Text(r.$3, style: const TextStyle(fontSize: 11, color: _brown)),
                    ]),
                  ),
                );
              }).toList(),
            ),
          ]),
        ),
      ),
    );
  }

  void _postMenu(String postId, Map<String, dynamic> d) {
    final mine = d['uid'] == _me;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('この投稿を消す'),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  await _col.doc(postId).delete();
                  _snack('消しました');
                } catch (_) {
                  _snack('消せませんでした', color: Colors.red);
                }
              },
            ),
          if (!mine) ...[
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: Colors.orange),
              title: const Text('通報する'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportPage(
                      userName: (d['name'] as String?) ?? 'このユーザー',
                      targetUid: (d['uid'] as String?) ?? '',
                      contentLabel: 'イベントの投稿',
                      contentRef: 'hiroba/${room.id}/hirobaPosts/$postId',
                      contentText: d['text'] as String?,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.red),
              title: const Text('この人をブロックする'),
              subtitle: const Text('この人の投稿が見えなくなり、あなたにスタンプも押せなくなります'),
              onTap: () {
                Navigator.pop(sheet);
                _confirmBlock((d['uid'] as String?) ?? '');
              },
            ),
          ],
          ListTile(
            leading: const Icon(Icons.close),
            title: const Text('閉じる'),
            onTap: () => Navigator.pop(sheet),
          ),
        ]),
      ),
    );
  }

  Future<void> _confirmBlock(String uid) async {
    final me = _me;
    if (uid.isEmpty || me == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('ブロックしますか？'),
        content: const Text('この人の投稿は、イベントやほかの場所で見えなくなります。あとからマイページの「ブロックした人」で外せます。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('やめる')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dc, true),
            child: const Text('ブロック'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FirebaseFirestore.instance
          .collection('blocks')
          .doc(me)
          .collection('blocked')
          .doc(uid)
          .set({'createdAt': FieldValue.serverTimestamp()});
      _snack('ブロックしました', color: Colors.orange);
    } catch (_) {
      _snack('ブロックできませんでした', color: Colors.red);
    }
  }

  void _showStamps() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('スタンプだけ送る', style: TextStyle(fontWeight: FontWeight.bold, color: _brown)),
            const SizedBox(height: 4),
            Text('文を考えなくても大丈夫。押すとすぐ送られます',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: quickStamps
                  .map((s) => InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.pop(sheet);
                          _send(s);
                        },
                        child: Container(
                          width: 62,
                          height: 62,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: room.colors.first.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(s, style: const TextStyle(fontSize: 32)),
                        ),
                      ))
                  .toList(),
            ),
          ]),
        ),
      ),
    );
  }

  // ---------- イベントで書きこむ以外にできること ----------

  late final OnlineEvent? _ev = widget.previewEvent ?? eventOfRoom(room, DateTime.now());
  bool _justJoined = false;
  bool _previewJoined = false;
  final List<_PostItem> _previewMine = [];
  StreamSubscription<Map<String, dynamic>>? _evtSub;
  Map<String, dynamic> _evt = const {};
  List<String> _doneUsers = const [];
  List<String> _rsvpUsers = const [];
  Map<String, dynamic>? _myPet;

  String get _key => evtKey(room);
  bool get _isFes => room.id.startsWith('fes_');

  void _initExtras() {
    _evtSub = myEvtStream().listen((e) {
      if (mounted) setState(() => _evt = e);
    }, onError: (e) => debugPrint('イベントの記録の読みこみエラー: $e'));
    _loadCounts();
    _loadMyPet();
    _loadLast();
    // チャレンジは、ほかの人の「やった！」がときどき写真の上で起きるように、1分ごとに数えなおす
    if (room.id == 'challenge') {
      _countTimer = Timer.periodic(const Duration(seconds: 60), (_) => _loadCounts());
    }
  }

  // ---------- 12/2 社長「見てる側も面白い要素・何か起こる」：写真の上で起こすこと ----------

  final _stage = StageController();
  Timer? _demoTimer;
  Timer? _countTimer;
  final _rnd = math.Random();
  final Set<String> _seenPosts = {};
  bool _seenReady = false;
  bool _doneReady = false;
  bool _goalFw = false;
  List<String> _walkerIds = const [];
  final Set<String> _previewDays = {};
  LastTimeInfo? _last;

  bool get _night {
    final h = DateTime.now().hour;
    return h >= 18 || h < 5;
  }

  // 新しく来た投稿を、写真の上でも見せる（写真→フラッシュ、ひとこと→その子のふきだし、お祭り→花火）
  void _noticeNew(List<_PostItem> posts) {
    if (!_seenReady) {
      _seenPosts.addAll(posts.map((p) => p.id));
      _seenReady = true;
      return;
    }
    final fresh = posts.where((p) => !_seenPosts.contains(p.id)).toList();
    if (fresh.isEmpty) return;
    _seenPosts.addAll(fresh.map((p) => p.id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final p in fresh.take(3)) {
        final u = p.d['uid'];
        final hidden = p.d['name'] == hiddenName;
        final String? id = (u == 'me' || (u is String && u == _me)) ? 'me' : (hidden || u is! String ? null : u);
        if (_okSrc(p.d['imageUrl']) != null) {
          _stage.flash();
          if (id != null) _stage.cheer(id, text: 'パシャ！');
        } else {
          final t = ((p.d['text'] as String?) ?? '').trim();
          if (id != null && t.isNotEmpty) _stage.say(id, t);
        }
        if (_isFes) _stage.fireworks(count: 1);
      }
    });
  }

  // テスト用のページ：ほかの人が動いているように、ときどき起こす
  void _startDemo() {
    const talk = ['うちもそうです', 'わかります！', 'それ気になってました', 'はじめて知りました', 'こんばんは〜'];
    const wish = ['ずっと元気でいてね', 'いっぱいお散歩できますように', '来年もいっしょに'];
    _demoTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted) return;
      final ids = _walkerIds.where((x) => x != 'me').toList();
      if (ids.isEmpty) return;
      final id = ids[_rnd.nextInt(ids.length)];
      if (room.id == 'challenge') {
        _stage.cheer(id);
      } else if (room.id == 'photo') {
        _stage.flash();
        _stage.cheer(id, text: 'パシャ！');
      } else if (room.id == 'talk') {
        _stage.say(id, talk[_rnd.nextInt(talk.length)]);
      } else {
        _stage.fireworks(count: 2);
        _stage.say(id, wish[_rnd.nextInt(wish.length)]);
      }
    });
  }

  // 前回の同じイベントの結果（知人のメモ「イベントでも実績や目標が必要」）
  Future<void> _loadLast() async {
    final ev = _ev;
    if (ev == null) return;
    final prev = previousEventOf(ev);
    if (prev == null) {
      if (mounted) setState(() => _last = const LastTimeInfo(label: '前回', first: true));
      return;
    }
    final label = prev.kind == 'fes' ? '前回（${prev.start.year}年）' : '前回（${prev.start.month}/${prev.start.day}）';
    try {
      final q = await FirebaseFirestore.instance
          .collection('hiroba')
          .doc(prev.roomId)
          .collection('hirobaPosts')
          .where('span', isEqualTo: prev.span)
          .limit(300)
          .get();
      final uids = <String>{};
      final photos = <(String, int)>[];
      for (final d in q.docs) {
        final m = d.data();
        final u = m['uid'];
        if (u is String) uids.add(u);
        final url = _okImg(m['imageUrl']);
        if (url != null) {
          final paws = (((m['reactions'] as Map?)?['paw'] as List?) ?? const []).length;
          photos.add((url, paws));
        }
      }
      photos.sort((a, b) => b.$2.compareTo(a.$2));
      int? done;
      if (prev.kind == 'challenge') {
        done = (await evtUsers('done', prev.span.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_'))).length;
      }
      if (!mounted) return;
      setState(() => _last = LastTimeInfo(
            label: label,
            people: uids.length,
            posts: q.docs.length,
            photos: prev.kind == 'photo' ? photos.where((p) => p.$2 > 0).take(3).map((p) => p.$1).toList() : const [],
            doneCount: done,
            goal: prev.kind == 'challenge' ? (prev.goal ?? 100) : null,
            first: q.docs.isEmpty && (done ?? 0) == 0,
          ));
    } catch (e) {
      debugPrint('前回の結果を読みこめませんでした: $e');
      if (mounted) setState(() => _last = LastTimeInfo(label: label, first: true));
    }
  }

  Future<void> _loadMyPet() async {
    final me = _me;
    if (me == null) return;
    try {
      final q = await FirebaseFirestore.instance.collection('users').doc(me).collection('pets').limit(1).get();
      if (q.docs.isNotEmpty && mounted) setState(() => _myPet = q.docs.first.data());
    } catch (e) {
      debugPrint('ペットの読みこみエラー: $e');
    }
  }

  Future<void> _loadCounts() async {
    if (room.id == 'challenge') {
      final u = await evtUsers('done', _key);
      if (!mounted) return;
      final fresh = _doneReady ? u.where((x) => !_doneUsers.contains(x) && x != _me).toList() : const <String>[];
      setState(() => _doneUsers = u);
      _doneReady = true;
      for (final x in fresh.take(3)) {
        _stage.cheer(x);
      }
      final goal = _ev?.goal ?? 100;
      if (!_goalFw && u.length >= goal) {
        _goalFw = true;
        _stage.fireworks(count: 4);
        // 目標に届いたら、参加した人みんなにバッジ
        final me = _me;
        if (me != null && u.contains(me)) {
          evtSet(['badges', 'goal_$_key'], {'name': 'みんなで$goal匹たっせい', 'emoji': '🎆', 'at': FieldValue.serverTimestamp()});
        }
      }
    } else if (room.id == 'talk') {
      final u = await evtUsers('rsvp', _key);
      if (mounted) setState(() => _rsvpUsers = u);
    }
  }

  Set<String> get _myDays {
    final l = evtMap(_evt, 'days')[_key];
    return {if (l is List) ...l.whereType<String>(), ..._previewDays};
  }

  bool get _doneToday => _myDays.contains(dayKey(DateTime.now()));

  // 12/2 案「続けた日のカレンダー」：毎日押せる。みんなの合計に入るのは1回目だけ
  Future<void> _doDone() async {
    final today = dayKey(DateTime.now());
    final first = !_doneUsers.contains(widget.preview ? 'me' : _me);
    if (widget.preview) {
      setState(() {
        _previewJoined = true;
        _previewDays.add(today);
        if (first) _doneUsers = [..._doneUsers, 'me'];
      });
    } else {
      final me = _me;
      if (me == null) return;
      setState(() {
        _doneUsers = [..._doneUsers.where((u) => u != me), me];
        _previewDays.add(today); // 画面だけ先に
        _justJoined = true;
      });
      await evtSet(['done', _key], true);
      await evtSet(['days', _key], FieldValue.arrayUnion([today]));
      await evtJoin(room);
      if (!mounted) return;
    }
    // うちの子が歩き出してから、跳ぶ
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) _stage.cheer('me');
    });
    showHappyBurst(context,
        message: 'やりました！',
        sub: first ? 'みんなの合計に入りました。うちの子も写真の中を歩きます' : '足あとのスタンプが1つ増えました',
        emoji: '🎉',
        color: room.colors.last);
    if (!widget.preview) _loadCounts();
  }

  Future<void> _toggleRsvp(bool now) async {
    if (widget.preview) {
      setState(() => _previewJoined = !now);
      return;
    }
    final me = _me;
    if (me == null) return;
    if (!now) _justJoined = true;
    setState(() => _rsvpUsers = now ? _rsvpUsers.where((u) => u != me).toList() : [..._rsvpUsers, me]);
    await evtSet(['rsvp', _key], !now);
    if (!now) await evtJoin(room);
    _loadCounts();
  }

  Widget _facesRow(List<String> uids) {
    if (uids.isEmpty) return const SizedBox.shrink();
    final show = uids.take(8).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: SizedBox(
        height: 40,
        child: Stack(children: [
          for (var i = 0; i < show.length; i++)
            Positioned(
              left: 30.0 * i,
              child: _Appear(
                id: 'face_${room.id}_x_${show[i]}',
                delayMs: 150 + i * 70,
                pop: true,
                child: FutureBuilder<_Author?>(
                  future: _author(show[i]),
                  builder: (context, s) {
                    final img = s.data == null || s.data!.pets.isEmpty ? null : _okSrc(s.data!.pets.first['imageUrl']);
                    final a = s.data;
                    return GestureDetector(
                      onTap: a == null || img == null
                          ? null
                          : () => _tapWalker(StageWalker(
                                id: show[i],
                                petName: ((a.pets.first['name'] as String?) ?? '').trim(),
                                img: img,
                                owner: a.name,
                              )),
                      child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: room.colors.first.withValues(alpha: .2),
                        border: Border.all(color: Colors.white, width: 2),
                        image: img == null ? null : DecorationImage(image: stageImage(img), fit: BoxFit.cover),
                      ),
                      child: img == null ? Icon(Icons.pets, size: 15, color: room.colors.last) : null,
                    ));
                  },
                ),
              ),
            ),
        ]),
      ),
    );
  }

  List<Widget> _extras(List<_PostItem> docs) {
    final ev = _ev;
    final c = room.colors.last;
    final out = <Widget>[];
    final now = DateTime.now();
    final people = docs.map((d) => d.d['uid']).whereType<String>().toSet();
    if (ev != null) out.add(JoinPerksCard(joined: _joined, color: c, onTalk: _openTalk));
    if (room.id == 'challenge' && ev != null) {
      final goal = ev.goal ?? 100;
      final n = _doneUsers.length;
      out.add(GoalLastCard(
        goalText: 'みんなで$goal匹が「やった！」',
        goalNow: n >= goal ? 'いま$n匹。目標たっせい！' : 'いま$n匹。あと${goal - n}匹',
        progress: n / goal,
        info: _last,
        color: c,
        faces: _facesRow(_doneUsers),
      ));
      final days = <DateTime>[
        for (var d = DateTime(ev.start.year, ev.start.month, ev.start.day); d.isBefore(ev.end); d = d.add(const Duration(days: 1))) d,
      ];
      out.add(StreakDays(days: days, done: _myDays, color: c));
    }
    if (room.id == 'talk' && ev != null) {
      final ended = room.closesAt != null && !now.isBefore(room.closesAt!);
      if (ended) {
        final texts = docs.where((d) => ((d.d['text'] as String?) ?? '').trim().isNotEmpty).toList();
        int score(_PostItem p) =>
            ((p.d['reactions'] as Map?) ?? const {}).values.fold<int>(0, (a, v) => a + (v is List ? v.length : 0));
        texts.sort((a, b) => score(b).compareTo(score(a)));
        final best = texts.isNotEmpty && score(texts.first) > 0 ? texts.first : null;
        out.add(TalkSummaryCard(
          people: people.length,
          posts: docs.length,
          best: best == null ? null : (best.d['text'] as String).trim(),
          bestName: best == null ? '' : '${(best.d['name'] as String?) ?? ''}さん',
          color: c,
        ));
      }
      final rsvped = evtMap(_evt, 'rsvp')[_key] == true;
      if (!ended) {
        out.add(TalkBoard(
          start: ev.start,
          end: ev.end,
          theme: ev.theme,
          rsvpCount: _rsvpUsers.length,
          rsvped: rsvped || (widget.preview && _previewJoined),
          onRsvp: null,
          showButton: false,
          onTopic: (t) => _openComposer(text: t),
          color: c,
          faces: _facesRow(_rsvpUsers),
        ));
      }
      final before = now.isBefore(ev.start);
      out.add(GoalLastCard(
        goalText: '10人でおしゃべり',
        goalNow: before ? '参加予定 ${_rsvpUsers.length}人' : 'いま${people.length}人',
        progress: (before ? _rsvpUsers.length : people.length) / 10,
        info: _last,
        color: c,
      ));
    }
    if (_isFes && ev != null) {
      final goal = ev.goal ?? 100;
      out.add(GoalLastCard(
        goalText: 'みんなで$goalこ集める',
        goalNow: docs.length >= goal ? 'いま${docs.length}こ。目標たっせい！' : 'いま${docs.length}こ。あと${goal - docs.length}こ',
        progress: docs.length / goal,
        info: _last,
        color: c,
      ));
      out.add(LanternBoard(
        wishes: _wishes(docs),
        color: c,
        onWrite: _isOpen ? () => _openComposer(text: _wishHead) : null,
      ));
      out.add(OmikujiCard(
        drawnToday: _evt['omikuji'] == dayKey(DateTime.now()),
        onDrawn: () {
          evtSet(['omikuji'], dayKey(DateTime.now()));
          evtJoin(room);
        },
        onShare: (t) => _send(t),
        color: c,
      ));
      final rally = evtMap(_evt, 'rally')[_key];
      out.add(RallyCard(have: rally is List ? rally.whereType<String>().toSet() : <String>{}, color: c));
    }
    if (room.id == 'photo') {
      final all = _photoEntries(docs);
      final ended = ev != null && !now.isBefore(ev.end);
      final pick = _todayPhoto(all, ended);
      if (pick != null) {
        final who = pick.name.isEmpty ? '名無し' : pick.name;
        out.add(TodayPhotoCard(
          entry: pick,
          title: ended ? '優勝' : 'きょうの1枚',
          sub: ended ? '$whoさんの写真' : '$whoさん・いちばん応援が多い写真',
          color: c,
          onOpen: _openPhoto,
        ));
      }
      final top = all.where((p) => p.paws > 0).toList()..sort((a, b) => b.paws.compareTo(a.paws));
      if (top.isNotEmpty) out.add(PhotoPodium(top: top.take(3).toList(), color: c, onOpen: _openPhoto));
      out.add(GoalLastCard(
        goalText: 'みんなで写真を30枚',
        goalNow: all.length >= 30 ? 'いま${all.length}枚。目標たっせい！' : 'いま${all.length}枚。あと${30 - all.length}枚',
        progress: all.length / 30,
        info: _last,
        color: c,
      ));
    }
    return out;
  }

  static const _wishHead = 'ねがいごと：';

  void _openTalk() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EventTalkPage(room: room, eventKey: _key, title: room.name, preview: widget.preview),
      ),
    );
  }

  // ねがいごと：「ねがいごと：」で始まるひとこと（見本のページは見本の文）
  List<String> _wishes(List<_PostItem> docs) {
    final out = <String>[
      for (final d in docs)
        if (((d.d['text'] as String?) ?? '').startsWith(_wishHead) && d.d['text'].toString().length > _wishHead.length)
          (d.d['text'] as String).substring(_wishHead.length).trim(),
    ];
    if (widget.preview && out.length < 4) {
      out.addAll(const ['ずっと元気でいてね', '来年もいっしょに', 'おやつが毎日もらえますように', '病院がこわくなくなりますように', 'みんなの子が健康でいられますように', 'ねこじゃらしが上手になりますように']);
    }
    return out;
  }

  // 写真大会：きょう出た写真でいちばん応援が多い1枚（終わったあとは優勝の1枚）
  PhotoEntry? _todayPhoto(List<PhotoEntry> all, bool ended) {
    if (all.isEmpty) return null;
    final today = dayKey(DateTime.now());
    final list = ended
        ? all
        : all.where((p) {
            final t = _postById[p.id]?['createdAt'];
            return t is Timestamp ? dayKey(t.toDate()) == today : widget.preview;
          }).toList();
    if (list.isEmpty) return null;
    return list.reduce((a, b) => b.paws > a.paws ? b : a);
  }

  // 記念写真・バッジ
  Widget _toolRow() {
    Widget tool(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: Pressable(
            onTap: onTap,
            child: Container(
              height: 44,
              margin: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: room.colors.first.withValues(alpha: .4)),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 18, color: room.colors.last),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w800, color: _brown, fontSize: 13)),
              ]),
            ),
          ),
        );
    return Row(children: [
      tool(Icons.photo_camera_back_rounded, '記念写真をつくる', () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => KeepsakeFramePage(
              room: room,
              petImageUrl: _okImg(_myPet?['imageUrl']),
              petName: _myPet?['name'] as String?,
            ),
          ),
        );
      }),
      const SizedBox(width: 8),
      tool(Icons.military_tech_rounded, '参加バッジ ${evtMap(_evt, 'badges').length}', () {
        showModalBottomSheet(
          context: context,
          backgroundColor: const Color(0xFFFFFAF4),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          builder: (_) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('🏅 参加バッジ', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _brown)),
                const SizedBox(height: 4),
                Text('参加したイベントのバッジが集まります', style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                const SizedBox(height: 14),
                BadgeShelf(badges: evtMap(_evt, 'badges')),
              ]),
            ),
          ),
        );
      }),
    ]);
  }

  List<PhotoEntry> _photoEntries(List<_PostItem> docs) {
    final me = widget.preview ? 'me' : _me;
    final out = <PhotoEntry>[];
    for (final d in docs) {
      final m = d.d;
      final url = _okSrc(m['imageUrl']);
      if (url == null) continue;
      final paws = ((m['reactions'] as Map<String, dynamic>?)?['paw'] as List?) ?? const [];
      out.add(PhotoEntry(
        id: d.id,
        url: url,
        uid: (m['uid'] as String?) ?? '',
        name: m['name'] == hiddenName ? hiddenName : ((m['name'] as String?) ?? ''),
        paws: paws.length,
        voted: paws.contains(me),
      ));
    }
    return out;
  }

  // 12/1 社長「みんなの写真を押したときに何も表示しない」→ 画面いっぱいの写真。左右で次の写真、2回たたくか下のボタンで応援
  List<PhotoEntry> _shownPhotos = const [];
  void _openPhoto(PhotoEntry p) {
    final list = _shownPhotos.any((x) => x.id == p.id) ? _shownPhotos : [p];
    final start = math.max(0, list.indexWhere((x) => x.id == p.id));
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => _PhotoViewer(
        photos: list,
        start: start,
        color: room.colors.last,
        textOf: (id) => ((_postById[id]?['text'] as String?) ?? '').trim(),
        authorOf: (uid) => uid.isEmpty ? Future.value(null) : _author(uid),
        safeImg: _okSrc,
        onCheer: (x, voted) => _toggleReaction(x.id, 'paw', voted),
        onMenu: widget.preview ? null : (x) => _postMenu(x.id, _postById[x.id] ?? const <String, dynamic>{}),
      ),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  // ---------- 書いた人（ペットの写真・飼い主のプロフィール） ----------

  static final Map<String, Future<_Author?>> _authors = {};

  Future<_Author?> _author(String uid) => widget.preview
      ? Future.value(_previewAuthors[uid])
      : _authors.putIfAbsent(uid, () async {
        try {
          final db = FirebaseFirestore.instance;
          final u = await db.collection('users').doc(uid).get();
          final p = await db.collection('users').doc(uid).collection('pets').limit(4).get();
          final d = u.data() ?? const <String, dynamic>{};
          return _Author(
            name: ((d['name'] as String?) ?? '').trim(),
            icon: _okImg(d['profileImageUrl']),
            motto: ((d['motto'] as String?) ?? '').trim(),
            pets: p.docs.map((e) => e.data()).toList(),
          );
        } catch (e) {
          debugPrint('書いた人を読みこめませんでした: $e');
          return null;
        }
      });

  void _showAuthor(String uid, _Author a) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFFFFAF4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: room.colors.first.withValues(alpha: .2),
                backgroundImage: a.icon == null ? null : NetworkImage(a.icon!),
                child: a.icon == null ? const Icon(Icons.person, color: _brown) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name.isEmpty ? '名無しさん' : a.name,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _brown)),
                  if (a.motto.isNotEmpty)
                    Text(a.motto, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            const Text('いっしょに暮らしている子', style: TextStyle(fontWeight: FontWeight.w800, color: _brown)),
            const SizedBox(height: 10),
            if (a.pets.isEmpty)
              Text('まだ登録されていません', style: TextStyle(color: Colors.grey[600]))
            else
              SizedBox(
                height: 112,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final p in a.pets)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: SizedBox(
                        width: 84,
                        child: Column(children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: room.colors.first.withValues(alpha: .15),
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))],
                              image: _okSrc(p['imageUrl']) == null
                                  ? null
                                  : DecorationImage(image: stageImage(_okSrc(p['imageUrl'])!), fit: BoxFit.cover),
                            ),
                            child: _okSrc(p['imageUrl']) == null
                                ? Icon(Icons.pets, size: 30, color: room.colors.last)
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text((p['name'] as String?) ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _brown)),
                          Text((p['type'] as String?) ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                        ]),
                      ),
                    ),
                ]),
              ),
            const SizedBox(height: 6),
            Text('イベントの中では、プロフィールを見ることだけができます', style: TextStyle(fontSize: 11, color: Colors.grey[600])),
          ]),
        ),
      ),
    );
  }

  // ---------- 画面 ----------
  // 11/25 社長「スマホのこと考えてる？絵を多めに。もっとリアルに。写真が動くやつ。イベントなんだからちゃんと考えて」
  //  ・いちばん上：イベントの本物の写真（画面の半分）。その中を参加している子の写真が歩く
  //  ・下のボタンは1つだけ（チャレンジは「やった！」、話しあい会は「参加する」、写真大会は「写真を出す」…）
  //  ・中身は写真が先（2列で大きく）。ひとことはそのあと
  //  ・書く欄は、ボタンを押したときだけ下から出す（ふだんの画面を広く）

  late Stream<QuerySnapshot<Map<String, dynamic>>> _streamObj = _makeStream();
  Timer? _slowTimer;
  bool _slow = false;
  final Map<String, Map<String, dynamic>> _postById = {};
  final Map<String, _Author?> _walkerAuthors = {};

  Stream<QuerySnapshot<Map<String, dynamic>>> _makeStream() {
    _slowTimer?.cancel();
    _slow = false;
    _slowTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _slow = true);
    });
    return room.span == null
        ? _col.orderBy('createdAt', descending: true).limit(80).snapshots()
        : _col.where('span', isEqualTo: room.span).limit(300).snapshots();
  }

  String get _status {
    final now = DateTime.now();
    final o = room.opensAt, c = room.closesAt;
    if (o != null && now.isBefore(o)) return '${whenText(o)}から';
    if (c != null && !now.isBefore(c)) return '終わりました（読むことはできます）';
    if (c != null) {
      final left = c.difference(now);
      return left.inHours >= 1 ? '開催中・あと${left.inHours}時間' : '開催中・あと${left.inMinutes + 1}分';
    }
    final ev = _ev;
    if (ev != null) {
      final left = ev.end.difference(now);
      if (left.inDays >= 1) return '開催中・あと${left.inDays}日';
      if (left.inHours >= 1) return '開催中・あと${left.inHours}時間';
    }
    return '開催中';
  }

  bool get _joined =>
      widget.preview ? _previewJoined : (_justJoined || evtMap(_evt, 'joined').containsKey(_key));

  String? _okSrc(dynamic u) =>
      _okImg(u) ?? (widget.preview && u is String && u.startsWith('assets/photos/') ? u : null);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F0),
      body: widget.preview
          ? _body([..._previewMine, ..._previewPosts])
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _streamObj,
              builder: (context, snap) {
                if (snap.hasError) return _body(const [], error: true);
                if (!snap.hasData) return _body(const [], loading: true);
                _slowTimer?.cancel();
                return ValueListenableBuilder<Set<String>>(
                  valueListenable: BlockedUsers.instance.ids,
                  builder: (context, blocked, _) {
                    final docs = snap.data!.docs.where((d) => !blocked.contains(d.data()['uid'])).toList();
                    int ms(QueryDocumentSnapshot<Map<String, dynamic>> d) {
                      final t = d.data()['createdAt'];
                      return t is Timestamp ? t.millisecondsSinceEpoch : 8640000000000000;
                    }

                    docs.sort((a, b) => ms(b).compareTo(ms(a)));
                    return _body([for (final d in docs) _PostItem(d.id, d.data())]);
                  },
                );
              },
            ),
      bottomNavigationBar: _actionBar(),
    );
  }

  Widget _body(List<_PostItem> posts, {bool loading = false, bool error = false}) {
    _postById
      ..clear()
      ..addEntries(posts.map((p) => MapEntry(p.id, p.d)));
    final me = widget.preview ? 'me' : _me;
    final everyone = <String>{};
    final uids = <String>[];
    for (final p in posts) {
      final u = p.d['uid'];
      if (u is! String) continue;
      everyone.add(u);
      if (u != me && !uids.contains(u) && p.d['name'] != hiddenName) uids.add(u);
    }
    final extra = room.id == 'challenge' ? _doneUsers : (room.id == 'talk' ? _rsvpUsers : const <String>[]);
    for (final u in extra) {
      everyone.add(u);
      if (u != me && !uids.contains(u)) uids.add(u);
    }
    if (!loading && !error) _noticeNew(posts);
    final photos = _photoEntries(posts);
    _shownPhotos = photos;
    final texts = posts.where((p) => _okSrc(p.d['imageUrl']) == null).toList();
    final screenH = MediaQuery.of(context).size.height;
    final stageH = math.min(screenH * .62, 530.0); // 12/1 社長「写真がちょっと狭すぎる」
    final c = room.colors.last;
    return CustomScrollView(slivers: [
      _stageBar(stageH, uids, everyone.length, photo: _stagePhoto(photos)),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
        sliver: SliverList(delegate: SliverChildListDelegate([..._extras(posts), _toolRow()])),
      ),
      if (photos.isNotEmpty) ...[
        _sectionTitle(room.id == 'photo' ? 'みんなの写真（${photos.length}枚）' : 'みんなの写真', '2回たたくと応援できます'),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .78,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, i) => _Appear(id: 'tile_${photos[i].id}', delayMs: i < 6 ? 80 + i * 60 : 0, child: _photoTile(photos[i])),
              childCount: photos.length,
            ),
          ),
        ),
      ],
      if (texts.isNotEmpty) ...[
        _sectionTitle('みんなのひとこと', null),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => _Appear(
                id: 'post_${texts[i].id}',
                delayMs: i < 6 ? 80 + i * 60 : 0,
                child: _post(texts[i].id, texts[i].d),
              ),
              childCount: texts.length,
            ),
          ),
        ),
      ],
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: error
              ? _retry('みんなの投稿を読みこめませんでした。電波のよいところで、もう一度ためしてください')
              : loading
                  ? Center(
                      child: _slow
                          ? _retry('読みこみに時間がかかっています')
                          : SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: c)),
                    )
                  : posts.isEmpty
                      ? Column(children: [
                          Icon(Icons.pets, size: 34, color: c.withValues(alpha: .5)),
                          const SizedBox(height: 6),
                          const Text('まだだれも書いていません。いちばん乗りをどうぞ',
                              textAlign: TextAlign.center, style: TextStyle(color: _brown, fontSize: 14)),
                        ])
                      : const SizedBox.shrink(),
        ),
      ),
    ]);
  }

  Widget _sectionTitle(String title, String? sub) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _brown)),
            const Spacer(),
            if (sub != null) Text(sub, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
          ]),
        ),
      );

  // いちばん上：イベントの写真と、歩く子たち
  // 写真大会は、いま1位の写真をいちばん上に（まだなければイベントの写真）
  String _stagePhoto(List<PhotoEntry> photos) {
    if (room.id != 'photo' || photos.isEmpty) return eventPhotoOf(room.id);
    final top = [...photos]..sort((a, b) => b.paws.compareTo(a.paws));
    return top.first.url;
  }

  Widget _stageBar(double stageH, List<String> uids, int people, {required String photo}) {
    final top = MediaQuery.of(context).padding.top;
    final ws = _walkers(uids);
    return SliverAppBar(
      pinned: true,
      expandedHeight: stageH,
      backgroundColor: room.colors.last,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      flexibleSpace: LayoutBuilder(builder: (context, c) {
        final minH = kToolbarHeight + top;
        final t = ((c.maxHeight - minH) / math.max(1, stageH - minH)).clamp(0.0, 1.0);
        return ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: stageH,
              child: EventStage(
                photo: photo,
                colors: room.colors,
                header: _stageHeader(people),
                walkers: ws,
                moreCount: math.max(0, people - ws.where((x) => !x.waiting).length),
                onTapWalker: _tapWalker,
                controller: _stage,
                autoFireworks: _isFes && (_night || widget.preview),
                canTreat: _joined,
                onTreatLocked: () => _snack('参加すると、おやつを投げられます'),
                topPad: top + kToolbarHeight - 4,
              ),
            ),
            IgnorePointer(child: Opacity(opacity: 1 - t, child: ColoredBox(color: room.colors.last))),
            Positioned(
              left: 56,
              right: 16,
              top: top,
              height: kToolbarHeight,
              child: IgnorePointer(
                child: Opacity(
                  opacity: (1 - t * 2).clamp(0.0, 1.0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(room.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }

  Widget _stageHeader(int people) {
    const shadow = [Shadow(color: Color(0x99000000), blurRadius: 8)];
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: _isOpen ? const Color(0xFFE84A5F) : Colors.black45,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(_status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _isOpen ? _Pulse(child: pill) : pill,
      const SizedBox(height: 10),
      Text(room.name,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, height: 1.15, shadows: shadow)),
      const SizedBox(height: 6),
      Text(room.prompt ?? room.desc,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white, height: 1.35, shadows: shadow)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .6)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.pets, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(people == 0 ? 'まだだれもいません。見るだけでも大丈夫' : (_isOpen ? '$people人が参加中' : '$people人が参加予定'),
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
        ]),
      ),
    ]);
  }

  // 歩く子：参加している人の、いちばん目のペットの写真
  List<StageWalker> _walkers(List<String> uids) {
    final out = <StageWalker>[];
    for (final u in uids.take(14)) {
      if (!_walkerAuthors.containsKey(u)) {
        _walkerAuthors[u] = null;
        _author(u).then((a) {
          if (mounted && a != null) setState(() => _walkerAuthors[u] = a);
        });
        continue;
      }
      final a = _walkerAuthors[u];
      if (a == null || a.pets.isEmpty) continue;
      final img = _okSrc(a.pets.first['imageUrl']);
      if (img == null) continue;
      out.add(StageWalker(
        id: u,
        petName: ((a.pets.first['name'] as String?) ?? '').trim(),
        img: img,
        owner: a.name,
      ));
    }
    final myImg = _okSrc(_myPet?['imageUrl']);
    if ((widget.preview || _me != null) && myImg != null) {
      out.insert(
        0,
        StageWalker(
          id: 'me',
          petName: ((_myPet?['name'] as String?) ?? 'うちの子').trim(),
          img: myImg,
          owner: 'あなた',
          me: true,
          waiting: !_joined,
        ),
      );
    }
    _walkerIds = out.where((x) => !x.waiting).map((x) => x.id).toList();
    return out;
  }

  // 歩いている子を押したとき：その子と飼い主のこと
  void _tapWalker(StageWalker w) {
    final c = room.colors.last;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFFFFFAF4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: w.me ? const Color(0xFFFFC83D) : Colors.white, width: 5),
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
                image: DecorationImage(image: stageImage(w.img), fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 12),
            Text(w.petName.isEmpty ? 'うちの子' : w.petName,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: _brown)),
            const SizedBox(height: 2),
            Text(w.me ? 'あなたの子' : '飼い主　${w.owner.isEmpty ? '名無しさん' : w.owner}',
                style: TextStyle(fontSize: 14, color: Colors.grey[700])),
            const SizedBox(height: 18),
            if (w.me && w.waiting) ...[
              const Text('イベントに参加すると、うちの子が写真の中を歩きます',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: _brown)),
              const SizedBox(height: 12),
            ],
            if (!w.me && _isOpen)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: c, shape: const StadiumBorder()),
                  onPressed: () {
                    Navigator.pop(sheet);
                    _openComposer(text: '${w.petName.isEmpty ? '' : '${w.petName}ちゃん、'}こんにちは！');
                  },
                  icon: const Icon(Icons.waving_hand_rounded),
                  label: const Text('あいさつする', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ),
              ),
            if (!w.me && !widget.preview) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c,
                    side: BorderSide(color: c, width: 2),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () async {
                    Navigator.pop(sheet);
                    final a = await _author(w.id);
                    if (a != null && mounted) _showAuthor(w.id, a);
                  },
                  icon: const Icon(Icons.badge_outlined),
                  label: const Text('プロフィールを見る', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  // 写真の1枚（2列）
  Widget _photoTile(PhotoEntry p) {
    final c = room.colors.last;
    final d = _postById[p.id] ?? const <String, dynamic>{};
    final hidden = d['name'] == hiddenName;
    return GestureDetector(
      onTap: () => _openPhoto(p),
      onDoubleTap: () {
        if (!p.voted) _toggleReaction(p.id, 'paw', false);
        setState(() => _pawBurst = p.id);
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted && _pawBurst == p.id) setState(() => _pawBurst = null);
        });
      },
      onLongPress: widget.preview ? null : () => _postMenu(p.id, d),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(fit: StackFit.expand, children: [
          Image(
            image: stageImage(p.url),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEDE6DE)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.55, 1],
                colors: [Color(0x00000000), Color(0xAA000000)],
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Row(children: [
              Expanded(
                child: FutureBuilder<_Author?>(
                  future: hidden || p.uid.isEmpty ? Future.value(null) : _author(p.uid),
                  builder: (context, s) {
                    final a = s.data;
                    final pet = a == null || a.pets.isEmpty ? null : a.pets.first;
                    final petImg = pet == null ? null : _okSrc(pet['imageUrl']);
                    final title = pet == null || hidden ? p.name : ((pet['name'] as String?) ?? p.name);
                    return Row(children: [
                      if (petImg != null)
                        Container(
                          width: 26,
                          height: 26,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                            image: DecorationImage(image: stageImage(petImg), fit: BoxFit.cover),
                          ),
                        ),
                      Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
                      ),
                    ]);
                  },
                ),
              ),
              GestureDetector(
                onTap: () => _toggleReaction(p.id, 'paw', p.voted),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.voted ? c : Colors.white.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.pets, size: 14, color: p.voted ? Colors.white : c),
                    const SizedBox(width: 3),
                    Text('${p.paws}',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w900, color: p.voted ? Colors.white : _brown)),
                  ]),
                ),
              ),
            ]),
          ),
          if (_pawBurst == p.id) const Center(child: _PawBurst()),
        ]),
      ),
    );
  }

  Widget _retry(String text) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: const TextStyle(color: _brown)),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => setState(() => _streamObj = _makeStream()),
          child: const Text('もう一度読みこむ'),
        ),
      ]);

  // 下のボタン（1つだけ）
  Widget _actionBar() {
    final ev = _ev;
    final c = room.colors.last;
    final now = DateTime.now();
    final beforeTalk = room.id == 'talk' && ev != null && now.isBefore(ev.start);
    if (!_isOpen && !beforeTalk) return _closedBar();
    late String label;
    late IconData icon;
    VoidCallback? onTap;
    var soft = false;
    var chat = _isOpen;
    if (room.id == 'challenge') {
      final done = _doneToday;
      label = done ? 'きょうはやりました！ また明日' : 'やった！';
      icon = done ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded;
      onTap = done ? null : _doDone;
      soft = done;
    } else if (beforeTalk) {
      final r = evtMap(_evt, 'rsvp')[_key] == true || (widget.preview && _previewJoined);
      label = r ? '参加予定です（やめる）' : '参加する（予定に入れる）';
      icon = r ? Icons.event_available_rounded : Icons.event_rounded;
      onTap = () => _toggleRsvp(r);
      soft = r;
      chat = false;
    } else if (room.id == 'photo') {
      label = '写真を出す';
      icon = Icons.photo_camera_rounded;
      onTap = () => _openComposer(pickPhoto: true);
    } else if (_isFes && _evt['omikuji'] != dayKey(now) && !(widget.preview && _previewJoined)) {
      label = '今日のおみくじを引く';
      icon = Icons.auto_awesome_rounded;
      onTap = _openOmikuji;
    } else {
      label = room.allowPhoto ? '写真かひとことで参加' : 'ひとことで参加する';
      icon = Icons.edit_rounded;
      onTap = () => _openComposer();
      chat = false;
    }
    return Material(
      color: Colors.white,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(children: [
            Expanded(
              child: SizedBox(
                height: 56,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: soft ? c.withValues(alpha: .14) : c,
                    foregroundColor: soft ? c : Colors.white,
                    disabledBackgroundColor: c.withValues(alpha: .14),
                    disabledForegroundColor: c,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _sending ? null : onTap,
                  icon: Icon(icon, size: 24),
                  label: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
            if (chat) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                height: 56,
                child: IconButton(
                  tooltip: 'ひとことを書く',
                  style: IconButton.styleFrom(backgroundColor: c.withValues(alpha: .13)),
                  onPressed: () => _openComposer(),
                  icon: Icon(Icons.chat_bubble_rounded, color: c, size: 24),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  void _openOmikuji() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFFFFAF4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: OmikujiCard(
            drawnToday: false,
            onDrawn: () {
              if (widget.preview) {
                setState(() => _previewJoined = true);
                return;
              }
              evtSet(['omikuji'], dayKey(DateTime.now()));
              evtJoin(room);
              setState(() => _justJoined = true);
            },
            onShare: (t) {
              Navigator.pop(sheet);
              _send(t);
            },
            color: room.colors.last,
          ),
        ),
      ),
    );
  }

  // 書く欄（下から出す）
  Future<void> _openComposer({String? text, bool pickPhoto = false}) async {
    if (!_isOpen) {
      _snack(_closedText);
      return;
    }
    if (text != null) {
      _ctrl.text = text;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    }
    if (pickPhoto && _imageUrl == null && !widget.preview) {
      await _pickImage();
      if (!mounted || _imageUrl == null) return;
    }
    if (pickPhoto && widget.preview && _imageUrl == null) {
      setState(() => _imageUrl = 'assets/photos/pet_me.jpg');
    }
    final starters = [...room.starters, ...commonStarters];
    final c = room.colors.last;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheet) => StatefulBuilder(builder: (ctx, setS) {
        void both(VoidCallback f) {
          setState(f);
          setS(() {});
        }

        Future<void> send() async {
          final ok = await _send(_ctrl.text);
          if (ok && ctx.mounted) {
            Navigator.pop(ctx);
          } else {
            setS(() {});
          }
        }

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(room.id == 'photo' ? '写真を出す' : 'ひとことで参加',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _brown)),
                  ),
                  IconButton(tooltip: '閉じる', onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                ]),
                const SizedBox(height: 4),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in starters)
                    Pressable(
                      onTap: () {
                        _ctrl.text = t;
                        _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
                        _focus.requestFocus();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: c.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(t, style: const TextStyle(fontSize: 13, color: _brown, fontWeight: FontWeight.w700)),
                      ),
                    ),
                ]),
                const SizedBox(height: 12),
                if (_imageUrl != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, right: 6),
                    child: Row(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image(image: stageImage(_imageUrl!), width: 72, height: 72, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('この写真を出します。ひとことは、なくても大丈夫',
                            style: TextStyle(fontSize: 13, color: _brown)),
                      ),
                      IconButton(
                        tooltip: '写真をやめる',
                        icon: const Icon(Icons.close),
                        onPressed: () => both(() => _imageUrl = null),
                      ),
                    ]),
                  ),
                Row(children: [
                  if (room.allowPhoto)
                    IconButton(
                      tooltip: '写真をえらぶ',
                      icon: _uploading
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.add_photo_alternate_rounded, color: c, size: 28),
                      onPressed: _sending || _uploading
                          ? null
                          : () async {
                              setS(() {});
                              await _pickImage();
                              setS(() {});
                            },
                    ),
                  IconButton(
                    tooltip: 'スタンプだけ送る',
                    icon: Icon(Icons.emoji_emotions_rounded, color: c, size: 28),
                    onPressed: _sending
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            _showStamps();
                          },
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _focus,
                      autofocus: _imageUrl == null,
                      maxLength: 140,
                      minLines: 1,
                      maxLines: 4,
                      style: const TextStyle(fontSize: 16),
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: room.allowPhoto ? 'ひとこと（写真だけでもOK）' : 'ひとことどうぞ',
                        filled: true,
                        fillColor: const Color(0xFFF5F0EB),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '送る',
                    icon: _sending
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(Icons.send_rounded, color: c, size: 28),
                    onPressed: _sending ? null : send,
                  ),
                ]),
                InkWell(
                  onTap: () => both(() => _hideName = !_hideName),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 0, 4),
                    child: Row(children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _hideName,
                          visualDensity: VisualDensity.compact,
                          onChanged: (v) => both(() => _hideName = v ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          // コード点検 11/16：アプリを改造すれば、だれが書いたかは分かってしまう。正直に書く
                          _hideName ? '画面では「$hiddenName」と出ます（運営には分かります）' : '名前を出さずに書く',
                          style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        );
      }),
    );
  }

  // ---------- テスト用のページの見本 ----------

  static const _pv = 'assets/photos/';
  late final Map<String, _Author> _previewAuthors = {
    'p1': _Author(name: 'あや', icon: null, motto: '', pets: [{'name': 'こむぎ', 'type': '犬', 'imageUrl': '${_pv}pet_a.jpg'}]),
    'p2': _Author(name: 'みなと', icon: null, motto: '', pets: [{'name': 'ミルク', 'type': '猫', 'imageUrl': '${_pv}pet_b.jpg'}]),
    'p3': _Author(name: 'さき', icon: null, motto: '', pets: [{'name': 'もち', 'type': 'うさぎ', 'imageUrl': '${_pv}pet_c.jpg'}]),
    'p4': _Author(name: 'ゆう', icon: null, motto: '', pets: [{'name': 'ぎん', 'type': '猫', 'imageUrl': '${_pv}pet_d.jpg'}]),
    'p5': _Author(name: 'はる', icon: null, motto: '', pets: [{'name': 'ポテト', 'type': '犬', 'imageUrl': '${_pv}pet_e.jpg'}]),
    'p6': _Author(name: 'りく', icon: null, motto: '', pets: [{'name': 'あんず', 'type': '犬', 'imageUrl': '${_pv}pet_f.jpg'}]),
    'p7': _Author(name: 'そら', icon: null, motto: '', pets: [{'name': 'こてつ', 'type': '犬', 'imageUrl': '${_pv}pet_g.jpg'}]),
    'p8': _Author(name: 'めい', icon: null, motto: '', pets: [{'name': 'だいふく', 'type': 'ハムスター', 'imageUrl': '${_pv}pet_h.jpg'}]),
    'p9': _Author(name: 'けい', icon: null, motto: '', pets: [{'name': 'ぴーちゃん', 'type': '小鳥', 'imageUrl': '${_pv}pet_i.jpg'}]),
    'p10': _Author(name: 'なな', icon: null, motto: '', pets: [{'name': 'ゆき', 'type': '猫', 'imageUrl': '${_pv}pet_j.jpg'}]),
    'p11': _Author(name: 'たく', icon: null, motto: '', pets: [{'name': 'きなこ', 'type': '犬', 'imageUrl': '${_pv}pet_k.jpg'}]),
    'p12': _Author(name: 'ゆい', icon: null, motto: '', pets: [{'name': 'くるみ', 'type': 'ハムスター', 'imageUrl': '${_pv}pet_l.jpg'}]),
  };

  late final List<_PostItem> _previewPosts = [
    _PostItem('s1', {'uid': 'p1', 'name': 'あや', 'text': 'うちのこむぎです！', 'imageUrl': '${_pv}pet_a.jpg', 'reactions': {'paw': ['a', 'b', 'c', 'd', 'e']}}),
    _PostItem('s2', {'uid': 'p2', 'name': 'みなと', 'text': '', 'imageUrl': '${_pv}pet_b.jpg', 'reactions': {'paw': ['a', 'b', 'c']}}),
    _PostItem('s3', {'uid': 'p3', 'name': 'さき', 'text': 'やりました！ うちのもちも元気です', 'reactions': {'paw': ['a']}}),
    _PostItem('s4', {'uid': 'p4', 'name': 'ゆう', 'text': '', 'imageUrl': '${_pv}pet_d.jpg', 'reactions': {'paw': ['a', 'b']}}),
    _PostItem('s5', {'uid': 'p5', 'name': 'はる', 'text': 'はじめて参加します！よろしくお願いします', 'reactions': <String, dynamic>{}}),
    _PostItem('s6', {'uid': 'p6', 'name': 'りく', 'text': '', 'imageUrl': '${_pv}pet_f.jpg', 'reactions': {'paw': ['a']}}),
    _PostItem('s7', {'uid': 'p9', 'name': 'けい', 'text': 'ぴーちゃんも参加です', 'imageUrl': '${_pv}pet_i.jpg', 'reactions': {'paw': ['a', 'b']}}),
    _PostItem('s8', {'uid': 'p8', 'name': 'めい', 'text': '', 'imageUrl': '${_pv}pet_h.jpg', 'reactions': {'paw': ['a', 'b', 'c', 'd']}}),
  ];

  void _initPreview() {
    _myPet = {'name': 'うちの子', 'imageUrl': '${_pv}pet_me.jpg'};
    _doneUsers = ['p1', 'p2', 'p3', 'p4', 'p5', 'p6', 'p7', 'p8', 'p9', 'p10', 'p11', 'p12', for (var i = 0; i < 19; i++) 'x$i'];
    _rsvpUsers = ['p1', 'p3', 'p5', 'p6'];
    // 前回の結果の見本
    final ev = _ev;
    final prev = ev == null ? null : previousEventOf(ev);
    final label = prev == null ? '前回' : '前回（${prev.start.month}/${prev.start.day}）';
    _last = switch (room.id) {
      'challenge' => LastTimeInfo(label: label, people: 64, posts: 41, doneCount: 87, goal: 100),
      'photo' => LastTimeInfo(label: label, people: 21, posts: 32, photos: ['${_pv}pet_j.jpg', '${_pv}pet_k.jpg', '${_pv}pet_l.jpg']),
      'talk' => LastTimeInfo(label: label, people: 12, posts: 58),
      _ => LastTimeInfo(label: label, first: true),
    };
  }

  String _time(dynamic ts) {
    if (ts is! Timestamp) return 'いま';
    final t = ts.toDate();
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'いま';
    if (diff.inHours < 1) return '${diff.inMinutes}分前';
    if (diff.inDays < 1) return '${diff.inHours}時間前';
    return '${t.month}/${t.day}';
  }

  String? _pawBurst; // 2回タップで🐾を押したとき、少しだけ大きく出す

  Widget _post(String id, Map<String, dynamic> d, {int? rank}) {
    final me = _me;
    final uid = (d['uid'] as String?) ?? '';
    final mine = uid == me;
    final hidden = d['name'] == hiddenName;
    final text = (d['text'] as String?) ?? '';
    final img = _okSrc(d['imageUrl']);
    final onlyStamp = img == null && text.runes.length <= 2 && quickStamps.contains(text);
    final reactions = (d['reactions'] as Map<String, dynamic>?) ?? const {};
    final pawed = ((reactions['paw'] as List?) ?? const []).contains(me);
    final chips = <Widget>[];
    for (final r in hirobaReactions) {
      final list = (reactions[r.$1] as List?) ?? const [];
      if (list.isEmpty && r.$1 != 'paw') continue;
      final on = list.contains(me);
      chips.add(_ReactionChip(
        label: list.isEmpty ? '${r.$2} ${r.$3}' : '${r.$2} ${list.length}',
        on: on,
        color: room.colors.first,
        onTap: () => _toggleReaction(id, r.$1, on),
      ));
    }
    chips.add(_ReactionChip(label: '＋', on: false, color: room.colors.first, onTap: () => _pickReaction(id, reactions)));

    final header = FutureBuilder<_Author?>(
      future: hidden || uid.isEmpty ? Future.value(null) : _author(uid),
      builder: (context, s) {
        final a = s.data;
        final pet = a == null || a.pets.isEmpty ? null : a.pets.first;
        final petImg = pet == null ? null : _okSrc(pet['imageUrl']);
        final owner = hidden ? hiddenName : (mine ? 'あなた' : ((d['name'] as String?) ?? a?.name ?? '名無しさん'));
        return InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: a == null || hidden ? null : () => _showAuthor(uid, a),
          child: Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: room.colors.first.withValues(alpha: .18),
                  border: Border.all(color: mine ? room.colors.last : Colors.white, width: 2.5),
                  image: petImg == null ? null : DecorationImage(image: stageImage(petImg), fit: BoxFit.cover),
                ),
                child: petImg == null ? Icon(Icons.pets, size: 20, color: room.colors.last) : null,
              ),
              if (a?.icon != null && !hidden)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.white,
                    child: CircleAvatar(radius: 8.5, backgroundImage: NetworkImage(a!.icon!)),
                  ),
                ),
            ]),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pet == null || hidden ? owner : (pet['name'] as String?) ?? owner,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _brown)),
                if (pet != null && !hidden)
                  Text('${(pet['type'] as String?) ?? ''}・飼い主 $owner',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: Colors.grey[600])),
              ]),
            ),
            if (rank != null)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFFFC83D), borderRadius: BorderRadius.circular(10)),
                child: Text('$rank位', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _brown)),
              ),
            Text(_time(d['createdAt']), style: TextStyle(fontSize: 11, color: Colors.grey[500])),
          ]),
        );
      },
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: GestureDetector(
        onLongPress: () => _postMenu(id, d),
        onDoubleTap: () {
          if (!pawed) _toggleReaction(id, 'paw', false);
          setState(() => _pawBurst = id);
          Future.delayed(const Duration(milliseconds: 700), () {
            if (mounted && _pawBurst == id) setState(() => _pawBurst = null);
          });
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: mine ? room.colors.first.withValues(alpha: .6) : Colors.transparent, width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 10, offset: Offset(0, 3))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            header,
            const SizedBox(height: 10),
            Stack(alignment: Alignment.center, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (img != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: 4 / 5,
                      child: Image(image: stageImage(img),
                          fit: BoxFit.cover,
                          width: double.infinity,
                          errorBuilder: (_, __, ___) =>
                              const SizedBox(height: 80, child: Center(child: Text('写真を読みこめませんでした')))),
                    ),
                  ),
                if (img != null && text.isNotEmpty) const SizedBox(height: 8),
                if (onlyStamp)
                  Center(child: Text(text, style: const TextStyle(fontSize: 56)))
                else if (text.isNotEmpty)
                  Text(text, style: const TextStyle(fontSize: 15, color: _brown, height: 1.5)),
              ]),
              if (_pawBurst == id) const _PawBurst(),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 4, children: chips),
          ]),
        ),
      ),
    );
  }

  Widget _closedBar() {
    return Material(
      color: Colors.white,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            const Icon(Icons.schedule, color: _brown),
            const SizedBox(width: 10),
            Expanded(child: Text(_closedText, style: const TextStyle(color: _brown, fontSize: 15))),
          ]),
        ),
      ),
    );
  }
}

class _PostItem {
  const _PostItem(this.id, this.d);
  final String id;
  final Map<String, dynamic> d;
}

class _ReactionChip extends StatelessWidget {
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;
  const _ReactionChip({required this.label, required this.on, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: on ? color.withValues(alpha: 0.22) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? color : Colors.grey.shade300),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12, color: _brown)),
      ),
    );
  }
}

class _Author {
  final String name;
  final String? icon;
  final String motto;
  final List<Map<String, dynamic>> pets;
  const _Author({required this.name, required this.icon, required this.motto, required this.pets});
}

String? _okImg(dynamic u) => u is String && u.startsWith('https://') && u.length <= 600 ? u : null;

// ---------- イベントの部屋の動き（11/25 社長「イベントにもっとアニメーションを」） ----------
// 「動きを少なくする」設定の人には動かさない

// ゆっくり上下にゆれる（イベントの絵）
class _Bob extends StatefulWidget {
  const _Bob({required this.child});
  final Widget child;
  @override
  State<_Bob> createState() => _BobState();
}

class _BobState extends State<_Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return Transform.translate(
          offset: Offset(0, -6 * t),
          child: Transform.rotate(angle: (t - .5) * .12, child: child),
        );
      },
      child: widget.child,
    );
  }
}

// ふわっと大きくなったり小さくなったり（開催中の札）
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.08).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}

// 下からふわっと出てくる（カード・投稿・参加している子）。同じものは1回だけ
class _Appear extends StatefulWidget {
  const _Appear({required this.id, required this.child, this.delayMs = 0, this.pop = false});
  final String id;
  final Widget child;
  final int delayMs;
  final bool pop; // ぽんっと出る（顔の丸）
  static final Set<String> shown = {};
  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(milliseconds: widget.pop ? 420 : 520));
  bool _skip = false;

  @override
  void initState() {
    super.initState();
    _skip = _Appear.shown.contains(widget.id);
    _Appear.shown.add(widget.id);
    if (_skip) {
      _c.value = 1;
    } else {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_skip || reduceMotion(context)) return widget.child;
    final a = CurvedAnimation(parent: _c, curve: widget.pop ? Curves.elasticOut : Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Opacity(
        opacity: _c.value.clamp(0.0, 1.0),
        child: widget.pop
            ? Transform.scale(scale: .3 + .7 * a.value, child: child)
            : Transform.translate(offset: Offset(0, 24 * (1 - a.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

// イベントのカードの上に、紙ふぶきがゆっくり落ちる（開催中のときだけ）
class _Confetti extends StatefulWidget {
  const _Confetti({required this.colors});
  final List<Color> colors;
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _ConfettiPainter(_c.value, widget.colors)),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.colors);
  final double t;
  final List<Color> colors;
  static const _n = 22;

  @override
  void paint(Canvas canvas, Size size) {
    final palette = [...colors, const Color(0xFFFFD84D), const Color(0xFFFF8FB1), Colors.white];
    for (var i = 0; i < _n; i++) {
      final seed = (i * 7919) % 1000 / 1000;
      final speed = .6 + seed * .8;
      final y = ((t * speed + i / _n) % 1.0) * (size.height + 40) - 20;
      final x = (seed * size.width + 18 * math.sin((t * 2 * math.pi * speed) + i)) % size.width;
      final paint = Paint()..color = palette[i % palette.length].withValues(alpha: .85);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 2 * math.pi * (i.isEven ? 1 : -1) * speed);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 3.2, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2, 8, 4), const Radius.circular(1.5)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

// 2回タップで押した🐾が、ぽんっと大きくなって消える
class _PawBurst extends StatelessWidget {
  const _PawBurst();
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 650),
        builder: (_, v, child) => Opacity(
          opacity: v < .6 ? 1 : (1 - (v - .6) / .4).clamp(0.0, 1.0),
          child: Transform.scale(scale: .4 + Curves.elasticOut.transform(math.min(v * 1.4, 1)) * .9, child: child),
        ),
        child: const Icon(Icons.pets, size: 76, color: Colors.white, shadows: [Shadow(color: Color(0x88000000), blurRadius: 12)]),
      ),
    );
  }
}

// みんなの写真を、画面いっぱいで見る（12/1）
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({
    required this.photos,
    required this.start,
    required this.color,
    required this.textOf,
    required this.authorOf,
    required this.onCheer,
    required this.onMenu,
    required this.safeImg,
  });
  final String? Function(dynamic) safeImg; // 決まった場所の写真だけ出す
  final List<PhotoEntry> photos;
  final int start;
  final Color color;
  final String Function(String id) textOf;
  final Future<_Author?> Function(String uid) authorOf;
  final Future<void> Function(PhotoEntry p, bool voted) onCheer;
  final void Function(PhotoEntry p)? onMenu;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _pc = PageController(initialPage: widget.start);
  late int _i = widget.start;
  final Map<String, bool> _voted = {};
  String? _burst;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  bool _isVoted(PhotoEntry p) => _voted[p.id] ?? p.voted;
  int _paws(PhotoEntry p) => p.paws + ((_voted[p.id] ?? p.voted) == p.voted ? 0 : (p.voted ? -1 : 1));

  void _cheer(PhotoEntry p, {bool onlyOn = false}) {
    final v = _isVoted(p);
    if (onlyOn && v) {
      _showBurst(p);
      return;
    }
    setState(() => _voted[p.id] = !v);
    if (!v) _showBurst(p);
    widget.onCheer(p, v);
  }

  void _showBurst(PhotoEntry p) {
    setState(() => _burst = p.id);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _burst == p.id) setState(() => _burst = null);
    });
  }

  void _go(int d) {
    final n = _i + d;
    if (n < 0 || n >= widget.photos.length) return;
    _pc.animateToPage(n, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photos[_i];
    final pad = MediaQuery.of(context).padding;
    final many = widget.photos.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: _pc,
          itemCount: widget.photos.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) {
            final x = widget.photos[i];
            return GestureDetector(
              onDoubleTap: () => _cheer(x, onlyOn: true),
              child: Stack(fit: StackFit.expand, children: [
                InteractiveViewer(
                  minScale: 1,
                  maxScale: 3,
                  child: Center(
                    child: Image(
                      image: stageImage(x.url),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.image_not_supported_outlined, color: Colors.white54, size: 48),
                    ),
                  ),
                ),
                if (_burst == x.id) const Center(child: _PawBurst()),
              ]),
            );
          },
        ),
        // 上：とじる・何枚目か
        Positioned(
          left: 8,
          right: 8,
          top: pad.top + 6,
          child: Row(children: [
            _roundBtn(Icons.close_rounded, () => Navigator.pop(context)),
            const Spacer(),
            if (many)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(14)),
                child: Text('${_i + 1} / ${widget.photos.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
            const Spacer(),
            if (widget.onMenu != null) _roundBtn(Icons.more_horiz_rounded, () => widget.onMenu!(p)) else const SizedBox(width: 44),
          ]),
        ),
        // 左右：前の写真・次の写真（パソコンでもわかるように）
        if (many && _i > 0)
          Positioned(left: 6, top: 0, bottom: 160, child: Center(child: _roundBtn(Icons.chevron_left_rounded, () => _go(-1)))),
        if (many && _i < widget.photos.length - 1)
          Positioned(right: 6, top: 0, bottom: 160, child: Center(child: _roundBtn(Icons.chevron_right_rounded, () => _go(1)))),
        // 下：だれの子か・ひとこと・応援
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0xCC000000)],
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 40, 16, pad.bottom + 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                FutureBuilder<_Author?>(
                  key: ValueKey('who_${p.id}'),
                  future: p.name == hiddenName ? Future.value(null) : widget.authorOf(p.uid),
                  builder: (context, s) {
                    final a = s.data;
                    final pet = a == null || a.pets.isEmpty ? null : a.pets.first;
                    final img = pet == null ? null : widget.safeImg(pet['imageUrl']);
                    final petName = ((pet?['name'] as String?) ?? '').trim();
                    return Row(children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.color,
                          border: Border.all(color: Colors.white, width: 2),
                          image: img == null ? null : DecorationImage(image: stageImage(img), fit: BoxFit.cover),
                        ),
                        child: img == null ? const Icon(Icons.pets, color: Colors.white, size: 20) : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(petName.isEmpty ? p.name : petName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
                          if (petName.isNotEmpty && p.name != hiddenName)
                            Text('飼い主　${p.name}',
                                style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 12)),
                        ]),
                      ),
                    ]);
                  },
                ),
                if (widget.textOf(p.id).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(widget.textOf(p.id),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.5)),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    decoration: BoxDecoration(
                      color: _isVoted(p) ? Colors.white : widget.color,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(26),
                        onTap: () => _cheer(p),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.pets, size: 20, color: _isVoted(p) ? widget.color : Colors.white),
                          const SizedBox(width: 8),
                          Text(_isVoted(p) ? '応援しました（${_paws(p)}）' : '応援する（${_paws(p)}）',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: _isVoted(p) ? widget.color : Colors.white,
                              )),
                        ]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(many ? '写真を2回たたいても応援できます　左右で次の写真' : '写真を2回たたいても応援できます',
                      style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 11)),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap) => Material(
        color: Colors.white.withValues(alpha: .16),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white, size: 26)),
        ),
      );
}
