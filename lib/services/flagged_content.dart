// 通報がたまった投稿を、運営が見るまで自動でかくす（2026-12-15 社長「荒れないように」）
//
// しくみ：
//  ・通報すると、flags/{key} の count が1つ増える（同じ人は1回だけ。flags/{key}/by/{自分} が印）
//  ・3人以上が通報したら hidden になり、みんなの画面から消える（書いた本人には見える）
//  ・運営が「問題なし」にしたら cleared になり、もう自動ではかくれない
//  ・ルールは firestore.rules の match /flags、テストは tests/rules/t_flags.mjs
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class FlaggedContent {
  FlaggedContent._();
  static final FlaggedContent instance = FlaggedContent._();

  /// 何人から通報されたら、かくすか（ルールと同じ数）
  static const int threshold = 3;

  final ValueNotifier<Set<String>> hidden = ValueNotifier(<String>{});
  StreamSubscription? _sub;
  String? _forUid;

  /// 投稿の場所（例: petBrags/abc）を、flags の名前にする
  static String keyOf(String path) =>
      path.replaceAll('/', '__').replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  void ensureListening() {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == _forUid) return;
    _sub?.cancel();
    _forUid = me;
    hidden.value = <String>{};
    if (me == null) return;
    _sub = FirebaseFirestore.instance
        .collection('flags')
        .where('hidden', isEqualTo: true)
        .snapshots()
        .listen((s) => hidden.value = s.docs.map((d) => d.id).toSet(), onError: (_) {});
  }

  /// この投稿を出してよいか。かくれていても、書いた本人には見せる。
  bool visible(String path, [dynamic ownerUid]) {
    ensureListening();
    if (hidden.value.isEmpty) return true;
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (ownerUid is String && ownerUid == me) return true;
    return !hidden.value.contains(keyOf(path));
  }

  /// 通報したときに呼ぶ。失敗しても通報そのものは止めない。
  static Future<void> report(String path) async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    if (me == null || path.isEmpty) return;
    final key = keyOf(path);
    if (key.length < 3 || key.length > 400) return;
    final db = FirebaseFirestore.instance;
    final flagRef = db.collection('flags').doc(key);
    final byRef = flagRef.collection('by').doc(me);
    try {
      await db.runTransaction((tx) async {
        final by = await tx.get(byRef);
        if (by.exists) return; // もう通報ずみ
        final cur = await tx.get(flagRef);
        final count = ((cur.data()?['count'] as num?)?.toInt() ?? 0) + 1;
        final cleared = cur.data()?['cleared'] == true;
        final data = {
          'count': count,
          'hidden': count >= threshold && !cleared,
          'updatedAt': FieldValue.serverTimestamp(),
        };
        if (cur.exists) {
          tx.update(flagRef, data);
        } else {
          tx.set(flagRef, data);
        }
        tx.set(byRef, {'createdAt': FieldValue.serverTimestamp()});
      });
    } catch (e) {
      debugPrint('通報の数を数えられませんでした: $e');
    }
  }
}
