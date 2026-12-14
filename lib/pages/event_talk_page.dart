// 参加した人だけのチャット（12/7 社長「入った人全員がイベントのチャットに入れるようにして話せるように」）
//  ・イベントの部屋で「参加」した人だけが読めて、送れる（ルールでも止める：users/{uid}.evt.joined にそのイベントがあるか）
//  ・場所：hiroba/{部屋}/evchat/{イベントのキー}/msgs
//  ・送れるのは、自分のプロフィールの名前で、200文字まで。ひどい言葉・連絡先は送れない（ContentFilter）
//  ・長押しで、自分のメッセージは「消す」、ほかの人のは「通報」「ブロック」
//  ・ブロックした人のメッセージは出さない
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/flagged_content.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/blocked_users.dart';
import '../services/content_filter.dart';
import 'hiroba_data.dart';
import 'report_page.dart';

class EventTalkPage extends StatefulWidget {
  const EventTalkPage({
    super.key,
    required this.room,
    required this.eventKey,
    required this.title,
    this.preview = false,
  });
  final HirobaRoom room;
  final String eventKey;
  final String title;
  final bool preview;

  @override
  State<EventTalkPage> createState() => _EventTalkPageState();
}

class _Msg {
  const _Msg(this.id, this.uid, this.name, this.text, this.at);
  final String id, uid, name, text;
  final DateTime? at;
}

class _EventTalkPageState extends State<EventTalkPage> {
  final _input = TextEditingController();
  String _myName = '名無しさん';
  bool _sending = false;
  late final List<_Msg> _previewMsgs = [
    _Msg('p1', 'p1', 'あやさん', 'こんばんは！ はじめて参加しました', DateTime.now().subtract(const Duration(minutes: 14))),
    _Msg('p2', 'p3', 'ゆうさん', 'ようこそ〜！ うちの子もきょう「やった！」押しました', DateTime.now().subtract(const Duration(minutes: 12))),
    _Msg('p3', 'p5', 'みなとさん', 'ありがとうって伝えるの、ちょっと照れますね', DateTime.now().subtract(const Duration(minutes: 9))),
    _Msg('p4', 'p1', 'あやさん', 'わかります笑 でもしっぽふってくれました', DateTime.now().subtract(const Duration(minutes: 6))),
  ];

  String? get _me => widget.preview ? 'me' : FirebaseAuth.instance.currentUser?.uid;
  Color get _c => widget.room.colors.last;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance
      .collection('hiroba')
      .doc(widget.room.id)
      .collection('evchat')
      .doc(widget.eventKey)
      .collection('msgs');

  @override
  void initState() {
    super.initState();
    BlockedUsers.instance.ensureListening();
    if (widget.preview) {
      _myName = 'わたし';
    } else {
      _loadName();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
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

  void _snack(String t, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), backgroundColor: color));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    if (ContentFilter.blocked(context, [text])) return;
    if (widget.preview) {
      setState(() {
        _previewMsgs.add(_Msg('me${_previewMsgs.length}', 'me', _myName, text, DateTime.now()));
        _input.clear();
      });
      return;
    }
    final me = _me;
    if (me == null) return;
    setState(() => _sending = true);
    try {
      await _col.add({
        'uid': me,
        'name': _myName,
        'text': text.length > 200 ? text.substring(0, 200) : text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _input.clear();
    } catch (e) {
      debugPrint('参加した人のチャットに送れませんでした: $e');
      _snack('送れませんでした。もう一度ためしてください', color: Colors.red);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _menu(_Msg m) {
    final mine = m.uid == _me;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('このメッセージを消す'),
              onTap: () async {
                Navigator.pop(sheet);
                if (widget.preview) {
                  setState(() => _previewMsgs.removeWhere((x) => x.id == m.id));
                  return;
                }
                try {
                  await _col.doc(m.id).delete();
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
                if (widget.preview) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportPage(
                      userName: m.name,
                      targetUid: m.uid,
                      contentLabel: 'イベントの参加者のチャット',
                      contentRef: 'hiroba/${widget.room.id}/evchat/${widget.eventKey}/msgs/${m.id}',
                      contentText: m.text,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.red),
              title: const Text('この人をブロックする'),
              subtitle: const Text('この人のメッセージが見えなくなります'),
              onTap: () async {
                Navigator.pop(sheet);
                if (widget.preview) return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (dc) => AlertDialog(
                    title: const Text('ブロックしますか？'),
                    content: const Text('この人のメッセージや投稿が見えなくなります。相手には知らされません'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('やめる')),
                      TextButton(onPressed: () => Navigator.pop(dc, true), child: const Text('ブロックする')),
                    ],
                  ),
                );
                final me = _me;
                if (ok != true || me == null || m.uid.isEmpty) return;
                try {
                  await FirebaseFirestore.instance
                      .collection('blocks')
                      .doc(me)
                      .collection('blocked')
                      .doc(m.uid)
                      .set({'createdAt': FieldValue.serverTimestamp()});
                  if (mounted) _snack('ブロックしました');
                } catch (_) {
                  if (mounted) _snack('ブロックできませんでした', color: Colors.red);
                }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF4),
      appBar: AppBar(
        backgroundColor: _c,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${widget.title}のチャット', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const Text('参加した人だけが見られます', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: widget.preview ? _list(_previewMsgs.reversed.toList()) : _stream()),
          _inputBar(),
        ]),
      ),
    );
  }

  Widget _stream() {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: BlockedUsers.instance.ids,
      builder: (context, blocked, _) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _col.orderBy('createdAt', descending: true).limit(200).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('読みこめませんでした。イベントの部屋で「参加」すると見られます', textAlign: TextAlign.center),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final msgs = <_Msg>[
            for (final d in snap.data!.docs)
              if (!blocked.contains(d.data()['uid']) && FlaggedContent.instance.visible(d.reference.path, d.data()['uid']))
                _Msg(
                  d.id,
                  (d.data()['uid'] as String?) ?? '',
                  (d.data()['name'] as String?) ?? '',
                  (d.data()['text'] as String?) ?? '',
                  (d.data()['createdAt'] as Timestamp?)?.toDate(),
                ),
          ];
          return _list(msgs);
        },
      ),
    );
  }

  // 新しい順のリストを、下から上へならべる（いちばん新しいのが下）
  Widget _list(List<_Msg> newestFirst) {
    if (newestFirst.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.forum_rounded, size: 56, color: _c.withValues(alpha: .5)),
            const SizedBox(height: 12),
            const Text('まだだれも話していません。\n最初のひとことをどうぞ', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.5)),
          ]),
        ),
      );
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: newestFirst.length,
      itemBuilder: (_, i) => _bubble(newestFirst[i]),
    );
  }

  Widget _bubble(_Msg m) {
    final mine = m.uid == _me;
    final t = m.at;
    final time = t == null ? '' : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    return GestureDetector(
      onLongPress: () => _menu(m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          if (!mine)
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 3),
              child: Text(m.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.grey[700])),
            ),
          Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (mine) Text(time, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
            if (mine) const SizedBox(width: 6),
            Flexible(
              child: Container(
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .72),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: mine ? _c : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: mine ? null : Border.all(color: const Color(0x14000000)),
                ),
                child: Text(m.text,
                    style: TextStyle(fontSize: 16, height: 1.4, color: mine ? Colors.white : const Color(0xFF3D2B1F))),
              ),
            ),
            if (!mine) const SizedBox(width: 6),
            if (!mine) Text(time, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
          ]),
        ]),
      ),
    );
  }

  Widget _inputBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0x14000000))),
      ),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _input,
            maxLength: 200,
            minLines: 1,
            maxLines: 4,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: 'メッセージを書く',
              counterText: '',
              filled: true,
              fillColor: const Color(0xFFF5F1EC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 52,
          height: 52,
          child: IconButton(
            tooltip: '送る',
            style: IconButton.styleFrom(backgroundColor: _c),
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}
