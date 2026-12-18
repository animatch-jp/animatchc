import 'package:flutter/material.dart';
import '../widgets/art.dart';
import '../services/flagged_content.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const _reportReasons = [
  {'emoji': '🚨', 'title': '虐待・暴力目的の疑い', 'desc': '動物への虐待や暴力が疑われる'},
  {'emoji': '🍖', 'title': '食用目的の疑い', 'desc': '動物を食用にする目的が疑われる'},
  {'emoji': '💰', 'title': '詐欺・金銭目的', 'desc': '金銭を騙し取る目的が疑われる'},
  {'emoji': '🔞', 'title': '不適切なコンテンツ', 'desc': '不適切な画像や文章を投稿している'},
  {'emoji': '👤', 'title': 'なりすまし', 'desc': '他人のふりをしている'},
  {'emoji': '💬', 'title': 'ハラスメント', 'desc': '嫌がらせや脅迫をされた'},
  {'emoji': '🐾', 'title': 'その他', 'desc': '上記以外の問題がある'},
];

class ReportPage extends StatefulWidget {
  final String userName;
  final String targetUid;

  // 投稿やメッセージを通報するときだけ使う（人を通報するときは空のまま）
  // contentLabel: どこの投稿か（例: 質問掲示板の質問）
  // contentRef: Firestoreの場所（例: questions/abc123）
  // contentText: 通報する投稿の文（運営が確かめやすいように、先頭だけ送る）
  final String? contentLabel;
  final String? contentRef;
  final String? contentText;

  const ReportPage({
    super.key,
    required this.userName,
    required this.targetUid,
    this.contentLabel,
    this.contentRef,
    this.contentText,
  });

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
String? _selectedReason;
final _detailCtrl = TextEditingController();
bool _submitted = false;
bool _isLoading = false;

Future<void> _submitReport() async {
if (_selectedReason == null) return;
setState(() => _isLoading = true);
try {
final myUid = FirebaseAuth.instance.currentUser?.uid;
// 保存する項目は、これまでと同じにする（Firestoreのルールに合わせるため）。
// 投稿の通報では、どの投稿かを comment の先頭に書いておく。
// 投稿の通報なら、通報した人の数を数える（3人でかくれる）
if (widget.contentRef != null) await FlaggedContent.report(widget.contentRef!);
await FirebaseFirestore.instance.collection('reports').add({
'type': 'user',
'reporterId': myUid,
'targetId': widget.targetUid,
'reason': _selectedReason,
'comment': _buildComment(),
'createdAt': FieldValue.serverTimestamp(),
});
await _notifyAdmins();
setState(() {
_submitted = true;
_isLoading = false;
});
} catch (e) {
setState(() => _isLoading = false);
if (mounted) {
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
content: Text('送れませんでした。時間をおいて、もう一度ためしてください')));
}
}
}

// 運営のアカウントのベルに「新しい通報」を届ける（届けられなくても、通報は受け付ける）
Future<void> _notifyAdmins() async {
try {
final admins = await FirebaseFirestore.instance.collection('admins').get();
for (final a in admins.docs) {
await FirebaseFirestore.instance
.collection('notifications')
.doc(a.id)
.collection('items')
.add({
'type': 'adminReport',
// ルールで「送り主が自分」のときだけ届けられるので、送り主を入れる
'senderUid': FirebaseAuth.instance.currentUser?.uid,
'emoji': '🚨',
'title': '新しい通報があります',
'desc': '運営管理画面で確認してください（理由：${_selectedReason ?? ''}）',
'read': false,
'createdAt': FieldValue.serverTimestamp(),
});
}
} catch (_) {}
}

String _buildComment() {
final detail = _detailCtrl.text.trim();
final parts = <String>[];
if (widget.contentLabel != null) parts.add('[${widget.contentLabel}]');
if (widget.contentRef != null) parts.add('場所: ${widget.contentRef}');
final text = (widget.contentText ?? '').trim();
if (text.isNotEmpty) {
parts.add('内容: ${text.length > 80 ? '${text.substring(0, 80)}…' : text}');
}
if (detail.isNotEmpty) parts.add(parts.isEmpty ? detail : '詳細: $detail');
return parts.join('\n');
}
@override
Widget build(BuildContext context) {
  if (_submitted) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F5),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ArtIcon('🙏', size: 72),
            const SizedBox(height: 20),
            const Text('通報を受け付けました',
                style: TextStyle(fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF3D2B1F))),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text('内容を確認し適切に対応します\nご報告ありがとうございました',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14,
                      color: Colors.grey[600], height: 1.6)),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE8845A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 32, vertical: 14)),
              child: const Text('戻る',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  return Scaffold(
    backgroundColor: const Color(0xFFFFF8F5),
    appBar: AppBar(
      title: Text(widget.contentLabel != null ? '投稿を通報' : '${widget.userName}を通報',
          style: const TextStyle(fontWeight: FontWeight.w900,
              color: Color(0xFF3D2B1F))),
      backgroundColor: const Color(0xFFFFF8F5),
      elevation: 0,
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.red[200]!)),
            child: const Row(
              children: [
                Icon(Icons.info_rounded, color: Colors.red),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                      '通報内容は運営が確認します。\n虚偽の通報はアカウント停止になる場合があります。',
                      style: TextStyle(fontSize: 12,
                          color: Colors.red, height: 1.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('通報理由を選んでください',
              style: TextStyle(fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3D2B1F))),
          const SizedBox(height: 12),
          ..._reportReasons.map((reason) {
            final selected = _selectedReason == reason['title'];
            return GestureDetector(
              onTap: () => setState(() => _selectedReason = reason['title']),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: selected ? Colors.red[50] : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: selected ? Colors.red : Colors.grey[300]!),
                  boxShadow: [BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6, offset: const Offset(0, 2))],
                ),
                child: Row(
                  children: [
                    Text(reason['emoji'] as String,
                        style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(reason['title'] as String,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: selected
                                      ? Colors.red : const Color(0xFF3D2B1F))),
                          Text(reason['desc'] as String,
                              style: TextStyle(fontSize: 12,
                                  color: Colors.grey[600])),
                        ],
                      ),
                    ),
                    if (selected)
                      const Icon(Icons.check_circle_rounded, color: Colors.red),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          const Text('詳細（任意）',
              style: TextStyle(fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3D2B1F))),
          const SizedBox(height: 8),
          TextField(
            controller: _detailCtrl,
            maxLines: 4,
            maxLength: 300,
            decoration: InputDecoration(
              hintText: '詳しい状況を教えてください',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey[300]!)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Colors.red)),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _selectedReason == null || _isLoading ? null : _submitReport,
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('通報する',
                  style: TextStyle(fontSize: 16,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    ),
  );
}
}
