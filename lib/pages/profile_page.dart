import 'pet_detail_page.dart';
import '../widgets/animaru_loading.dart';
import '../services/content_filter.dart';
import 'edit_profile_page.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'delete_account_page.dart';
import 'notification_settings_page.dart';
import 'abuse_report_page.dart';
import 'package:flutter/material.dart';
import '../services/start_guide.dart';
import '../services/tab_reselect.dart';
import '../widgets/login_help.dart';
import '../widgets/motion.dart';
import 'notification_page.dart';
import 'privacy_page.dart';
import 'terms_page.dart';
import 'contact_page.dart';
import 'login_page.dart';
import '../services/cloudinary_service.dart';
import 'admin_page.dart';
import 'admin_report_tools.dart';
import 'block_list_page.dart';
import 'badge_progress_page.dart';
import 'help_page.dart';
import 'pet_records.dart';
import '../services/age_utils.dart';
import 'pet_profile_view.dart';
import 'pet_brag_page.dart';
import 'lost_pet_page.dart';
import 'hiroba_data.dart' show dayKey;


class PetData {
  String id;
  String name;
  String type;
  String age;
  String bio;
  List<String> tags;
  String? imageUrl;

  PetData({
    required this.id,
    required this.name,
    required this.type,
    required this.age,
    required this.bio,
    required this.tags,
    this.imageUrl,
  });
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // 運営かどうか（読めないときは、運営ではないとみなす）
  late final Future<bool> _isAdminFuture = _checkAdmin();

  Future<bool> _checkAdmin() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    try {
      final doc = await FirebaseFirestore.instance.collection('admins').doc(uid).get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }



  Map<String, dynamic>? _userData;
  String _userName = '';
  String _userAgeGroup = '';
  String _userPrefecture = '';
  String _userAnimal = '';
  String _userBio = '';
  String _userRelation = '';
  bool _isLoading = true;
  int _bragCount = 0;
  String _userMotto = '';
  List<String> _earnedBadges = [];
  List<String> _userInterests = [];
  List<String> _userSpots = [];
  List<PetData> _pets = [];
  // 12/9 作り直し：うちの子が主役のプロフィール
  List<ProfilePet> _ppets = [];
  List<ProfileStop> _stops = [];
  int _evtBadges = 0;


  // 下の「マイページ」をもう一度押すと、いちばん上にもどる
  final _scroll = ScrollController();
  void _toTop() => TabReselect.toTop([_scroll]);

  @override
  void initState() {
    super.initState();
    TabReselect.tabs[4].addListener(_toTop);
    _loadUserData();
  }

  @override
  void dispose() {
    TabReselect.tabs[4].removeListener(_toTop);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists && mounted) {
          final data = doc.data()!;
          _userData = data;

          final petsSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('pets')
              .get();

          final bragSnapshot = await FirebaseFirestore.instance
              .collection('petBrags')
              .where('uid', isEqualTo: user.uid)
              .get();

          setState(() {
            _userName = data['name'] ?? '';
            _userAgeGroup = AgeUtils.groupOf(data);
            _userPrefecture = data['prefecture'] ?? '';
            _userAnimal = data['animal'] ?? '';
            _userBio = data['bio'] ?? '';
            _userRelation = data['relation'] ?? '';
            _userMotto = data['motto'] ?? '';
            _userInterests = List<String>.from(data['interests'] ?? []);
            _userSpots = List<String>.from(data['spots'] ?? []);
            _bragCount = bragSnapshot.docs.length;
            _earnedBadges = List<String>.from(data['badges'] ?? []);


            final photosByPet = <String, List<(DateTime, String)>>{};
            for (final b in bragSnapshot.docs) {
              final m = b.data();
              final url = (m['imageUrl'] ?? '').toString();
              final pid = (m['petId'] ?? '').toString();
              if (url.isEmpty || pid.isEmpty) continue;
              final t = m['createdAt'];
              photosByPet.putIfAbsent(pid, () => []).add((t is Timestamp ? t.toDate() : DateTime(2000), url));
            }
            _ppets = petsSnapshot.docs.map((d) {
              final pp = ProfilePet.fromMap(d.id, d.data());
              final ph = photosByPet[d.id] ?? [];
              ph.sort((a, b) => b.$1.compareTo(a.$1));
              pp.photos = ph.map((e) => e.$2).toList();
              return pp;
            }).toList();
            final evt = data['evt'];
            final joined = evt is Map && evt['joined'] is Map ? evt['joined'] as Map : const {};
            _stops = [
              for (final v in joined.values)
                if (v is Map && v['at'] is Timestamp)
                  ProfileStop(
                    name: (v['name'] ?? '').toString(),
                    at: (v['at'] as Timestamp).toDate(),
                    room: (v['room'] ?? '').toString(),
                  ),
            ]..sort((a, b) => a.at.compareTo(b.at));
            _evtBadges = evt is Map && evt['badges'] is Map ? (evt['badges'] as Map).length : 0;

            _pets = petsSnapshot.docs.map((d) => PetData(
              id: d.id,
              name: d['name'] ?? '',
              type: d['type'] ?? '',
              age: (d['age'] ?? '').toString(),
              bio: d['bio'] ?? '',
              tags: List<String>.from(d['tags'] ?? []),
              imageUrl: d.data().containsKey('imageUrl')
                  ? d['imageUrl'] : null,
            )).toList();
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      print('🔥 データ取得エラー: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }
  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
            (route) => false,
      );
    }
  }

  void _addPet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _AddPetSheet(onAdd: (pet) {
          setState(() => _pets.add(pet));
          Navigator.pop(context);
          _loadUserData();
          // 新しい家族がふえた、うれしいとき
          showHappyBurst(context,
              message: '${pet.name.isEmpty ? 'うちの子' : pet.name}を登録しました',
              sub: 'これからよろしくね', emoji: '🐾');
        }),
      ),
    );
  }
  Future<void> _deletePet(PetData pet) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    // お世話の記録・記録帳も、いっしょに消す
    await PetRecords.deletePetWithData(FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('pets')
        .doc(pet.id));
    if (!mounted) return;
    setState(() => _pets.removeWhere((p) => p.id == pet.id));
    _loadUserData();
  }
  // うちの子の気分・うちの子のこと（ほかの人にも見える。文字数はアプリで20字まで）
  Future<void> _petUpdate(String petId, Map<String, String> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('pets')
          .doc(petId)
          .update(data);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('保存できませんでした。もう一度ためしてください'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _openEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfilePage(
          userData: {
            'name': _userName,
            'ageGroup': _userAgeGroup,
            'prefecture': _userPrefecture,
            'animal': _userAnimal,
            'gender': _userData?['gender'],
            'bio': _userBio,
            'relation': _userRelation,
            'motto': _userMotto,
            'interests': _userInterests,
            'spots': _userSpots,
            'profileImageUrl': _userData?['profileImageUrl'],
          },
        ),
      ),
    );
    if (result == true) _loadUserData();
  }

  void _openPetDetail(ProfilePet p) {
    final pet = _pets.where((x) => x.id == p.id).firstOrNull;
    if (pet == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PetDetailPage(
          uid: FirebaseAuth.instance.currentUser?.uid ?? '',
          petId: pet.id,
          petName: pet.name,
          petType: pet.type,
          petAge: pet.age,
          petBio: pet.bio,
          petTags: pet.tags,
          petImageUrl: pet.imageUrl,
        ),
      ),
    );
  }

  void _editPet(int index) {
    final pet = _pets[index];
    final nameCtrl = TextEditingController(text: pet.name);
    final typeCtrl = TextEditingController(text: pet.type);
    final ageCtrl = TextEditingController(text: pet.age);
    final bioCtrl = TextEditingController(text: pet.bio);
    List<String> selectedTags = List.from(pet.tags);
    String? imageUrl = pet.imageUrl;
    bool isUploadingImage = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('ペット情報を編集',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Center(
                  child: GestureDetector(
                    onTap: () async {
                      setModalState(() => isUploadingImage = true);
                      final url =
                      await CloudinaryService.pickAndUploadImage();
                      setModalState(() {
                        if (url != null) imageUrl = url;
                        isUploadingImage = false;
                      });
                      if (url == null && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('画像のアップロードに失敗しました。もう一度お試しください'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },

                    child: Stack(
                      children: [
                        Container(
                          width: 80, height: 80,
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: Colors.orange[50]),
                          child: isUploadingImage
                              ? const AnimaruLoading()
                              : imageUrl != null && imageUrl!.isNotEmpty
                              ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(imageUrl!,
                                  width: 80, height: 80,
                                  fit: BoxFit.cover))
                              : const Center(child: Text('🐾',
                              style: TextStyle(fontSize: 36))),
                        ),
                        Positioned(
                          right: 0, bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                                color: Color(0xFFE8845A),
                                shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt_rounded,
                                color: Colors.white, size: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _EditField(label: '名前', ctrl: nameCtrl, maxLength: 20),
                const SizedBox(height: 12),
                _EditField(label: '種類', ctrl: typeCtrl, maxLength: 20),
                const SizedBox(height: 12),
                _EditField(label: '年齢', ctrl: ageCtrl, maxLength: 20,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                _EditField(label: '自己紹介', ctrl: bioCtrl, maxLines: 3, maxLength: 300),
                const SizedBox(height: 16),
                const Text('性格タグ',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children:['元気', '人懐っこい', 'おっとり', 'やんちゃ', '甘えん坊',
                    '独立心強い', '賢い', '遊び好き', '食いしん坊', 'ビビリ']

                      .map((tag) {
                    final sel = selectedTags.contains(tag);
                    return GestureDetector(
                      onTap: () => setModalState(() => sel
                          ? selectedTags.remove(tag)
                          : selectedTags.add(tag)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                            color: sel
                                ? const Color(0xFFE8845A)
                                : Colors.grey[100],
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(tag,
                            style: TextStyle(fontSize: 12,
                                color: sel
                                    ? Colors.white
                                    : Colors.grey[700])),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final user = FirebaseAuth.instance.currentUser;
                      if (user == null) return;
                      if (ContentFilter.blocked(context, [nameCtrl.text, bioCtrl.text])) return;
                      await FirebaseFirestore.instance
                          .collection('users')
                          .doc(user.uid)
                          .collection('pets')
                          .doc(pet.id)
                          .update({
                        'name': nameCtrl.text,
                        'type': typeCtrl.text,
                        'age': ageCtrl.text,
                        'bio': bioCtrl.text,
                        'tags': selectedTags,
                        'imageUrl': imageUrl ?? '',
                      });
                      setState(() {
                        pet.name = nameCtrl.text;
                        pet.type = typeCtrl.text;
                        pet.age = ageCtrl.text;
                        pet.bio = bioCtrl.text;
                        pet.tags = selectedTags;
                        pet.imageUrl = imageUrl;
                      });
                      Navigator.pop(context);
                      _loadUserData();
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE8845A),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: const Text('保存',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('${pet.name}を消しますか？'),
                          content: const Text('記録帳も、いっしょに消えます'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('やめる')),
                            TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('消す', style: TextStyle(color: Colors.red))),
                          ],
                        ),
                      );
                      if (ok != true || !context.mounted) return;
                      Navigator.pop(context);
                      _deletePet(pet);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                    label: const Text('この子を消す', style: TextStyle(color: Colors.red)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFFFF8F5),
        body: Center(child: CircularProgressIndicator(
          color: Color(0xFFE8845A),
        )),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F5),
      appBar: AppBar(
        title: const Text('プロフィール',
            style: TextStyle(fontWeight: FontWeight.w900,
                color: Color(0xFF3D2B1F))),
        backgroundColor: const Color(0xFFFFF8F5),
        elevation: 0,
        actions: const [
          NotificationBellButton(icon: Icons.notifications_rounded),
        ],
      ),
      body: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          children: [
            PetProfileView(
              pets: _ppets,
              isMine: true,
              stops: _stops,
              badgeCount: _earnedBadges.length + _evtBadges,
              owner: ProfileOwner(
                name: _userName,
                ageGroup: _userAgeGroup,
                photo: _userData?['profileImageUrl'] as String?,
                motto: _userMotto,
                interests: _userInterests,
                spots: _userSpots,
              ),
              onMood: (p, m) => _petUpdate(p.id, {'mood': m, 'moodDay': dayKey(DateTime.now())}),
              onSaveFacts: (p, f) => _petUpdate(p.id, f),
              onAddPet: _addPet,
              onEditPet: (p) {
                final i = _pets.indexWhere((x) => x.id == p.id);
                if (i >= 0) _editPet(i);
              },
              onEditOwner: _openEditProfile,
              onRecords: _openPetDetail,
              onPhotos: (p) => Navigator.push(context, MaterialPageRoute(builder: (_) => const PetBragPage())),
              onLost: (p) => Navigator.push(context, MaterialPageRoute(builder: (_) => const LostPetPage())),
              onBadges: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BadgeProgressPage())),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    _MenuItem(
                      icon: Icons.help_outline_rounded,
                      label: '使い方ガイド',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const HelpPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.block_rounded,
                      label: 'ブロックリスト',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const BlockListPage())),
                    ),
                    const Divider(height: 1),


                    _MenuItem(
                      icon: Icons.notifications_rounded,
                      label: '通知設定🔔',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) =>
                              const NotificationSettingsPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.report_rounded,
                      label: '虐待を通報する🆘',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const AbuseReportPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.delete_forever_rounded,
                      label: 'アカウント削除',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const DeleteAccountPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.lock_rounded,
                      label: 'プライバシーポリシー',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const PrivacyPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.description_rounded,
                      label: '利用規約',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const TermsPage())),
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.flag_rounded,
                      label: '「はじめてのこと」をもう一度見る',
                      onTap: () async {
                        await StartGuide.restore();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('ホームに「はじめてのこと」を出しました')),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    _MenuItem(
                      icon: Icons.mail_rounded,
                      label: 'お問い合わせ',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => const ContactPage())),
                    ),
                    const Divider(height: 1),
                    // 運営管理画面は、運営（admins に入っている人）にだけ見せる
                    FutureBuilder<bool>(
                      future: _isAdminFuture,
                      builder: (context, snap) {
                        if (snap.data != true) return const SizedBox.shrink();
                        return _MenuItem(
                          icon: Icons.admin_panel_settings_rounded,
                          label: '運営管理画面',
                          trailing: const OpenReportCount(),
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute(
                                  builder: (_) => const AdminPage())),
                        );
                      },
                    ),

                    _MenuItem(
                      icon: Icons.logout_rounded,
                      label: 'ログアウト',
                      onTap: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (_) => AlertDialog(
                            title: const Text('ログアウト'),
                            // もう一度入るときに困らないように、ログインに使うメールアドレスを見せる
                            content: logoutNoteText(),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(context, false),
                                child: const Text('キャンセル'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(context, true),
                                child: const Text('ログアウト',
                                    style: TextStyle(color: Colors.red)),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) _logout();
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String label;
  const _StatItem(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: const TextStyle(fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFFE8845A))),
        Text(label,
            style: TextStyle(fontSize: 12, color: Colors.grey[600])),
      ],
    );
  }
}

class _EditField extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final TextInputType? keyboardType;
  final int maxLines;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  const _EditField({required this.label, required this.ctrl,
    this.keyboardType, this.maxLines = 1, this.inputFormatters, this.maxLength});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE8845A))),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }
}
class _AddPetSheet extends StatefulWidget {
  final Function(PetData) onAdd;
  const _AddPetSheet({required this.onAdd});

  @override
  State<_AddPetSheet> createState() => _AddPetSheetState();
}

class _AddPetSheetState extends State<_AddPetSheet> {
  final _nameCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  List<String> _selectedTags = [];
  String? _imageUrl;
  bool _isUploadingImage = false;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('ペットを追加',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Center(
            child: GestureDetector(
              onTap: () async {
                setState(() => _isUploadingImage = true);
                final url = await CloudinaryService.pickAndUploadImage();
                setState(() {
                  if (url != null) _imageUrl = url;
                  _isUploadingImage = false;
                });
                if (url == null && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('画像のアップロードに失敗しました。もう一度お試しください'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },

              child: Stack(
                children: [
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: Colors.orange[50]),
                    child: _isUploadingImage
                        ? const AnimaruLoading()
                        : _imageUrl != null
                        ? ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(_imageUrl!,
                            width: 80, height: 80,
                            fit: BoxFit.cover))
                        : const Center(child: Text('🐾',
                        style: TextStyle(fontSize: 36))),
                  ),
                  Positioned(
                    right: 0, bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                          color: Color(0xFFE8845A),
                          shape: BoxShape.circle),
                      child: const Icon(Icons.camera_alt_rounded,
                          color: Colors.white, size: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _EditField(label: '名前', ctrl: _nameCtrl, maxLength: 20),
          const SizedBox(height: 12),
          _EditField(label: '種類', ctrl: _typeCtrl, maxLength: 20),
          const SizedBox(height: 12),
          _EditField(label: '年齢', ctrl: _ageCtrl, maxLength: 20,
              keyboardType: TextInputType.number),
          const SizedBox(height: 12),
          _EditField(label: '自己紹介', ctrl: _bioCtrl, maxLines: 3, maxLength: 300),
          const SizedBox(height: 16),
          const Text('性格タグ',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children:['元気', '人懐っこい', 'おっとり', 'やんちゃ', '甘えん坊',
              '独立心強い', '賢い', '遊び好き', '食いしん坊', 'ビビリ']
                .map((tag) {
              final sel = _selectedTags.contains(tag);
              return GestureDetector(
                onTap: () => setState(() => sel
                    ? _selectedTags.remove(tag)
                    : _selectedTags.add(tag)),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                      color: sel
                          ? const Color(0xFFE8845A) : Colors.grey[100],
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(tag,
                      style: TextStyle(fontSize: 12,
                          color: sel ? Colors.white : Colors.grey[700])),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                if (_nameCtrl.text.isEmpty) return;
                if (ContentFilter.blocked(context, [_nameCtrl.text, _bioCtrl.text])) return;
                final user = FirebaseAuth.instance.currentUser;
                if (user == null) return;
                final petData = {
                  'name': _nameCtrl.text,
                  'type': _typeCtrl.text,
                  'age': _ageCtrl.text,
                  'bio': _bioCtrl.text,
                  'tags': _selectedTags,
                  'imageUrl': _imageUrl ?? '',
                  'createdAt': FieldValue.serverTimestamp(),
                };
                final docRef = await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .collection('pets')
                    .add(petData);
                widget.onAdd(PetData(
                  id: docRef.id,
                  name: _nameCtrl.text,
                  type: _typeCtrl.text,
                  age: _ageCtrl.text,
                  bio: _bioCtrl.text,
                  tags: _selectedTags,
                  imageUrl: _imageUrl,
                ));
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE8845A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 14)),
              child: const Text('追加する',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  const _MenuItem(
      {required this.icon, required this.label, required this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFE8845A), size: 22),
            const SizedBox(width: 14),
            Expanded(
                child: Text(label,
                    style: const TextStyle(fontSize: 15,
                        color: Color(0xFF3D2B1F)))),
            if (trailing != null) trailing!,
            const Icon(Icons.chevron_right_rounded,
                color: Colors.grey, size: 20),
          ],
        ),
      ),
    );
  }
}
class _BadgeItem extends StatelessWidget {
  final String emoji;
  final String label;
  final String sublabel;
  final bool earned;

  const _BadgeItem({
    required this.emoji,
    required this.label,
    required this.sublabel,
    required this.earned,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: earned
                  ? const LinearGradient(
                  colors: [Color(0xFFE8845A), Color(0xFFF4A261)])
                  : null,
              color: earned ? null : Colors.grey[200],
            ),
            child: Center(
              child: Text(emoji,
                  style: TextStyle(
                      fontSize: 28,
                      color: earned ? null : Colors.grey[400])),
            ),
          ),
          const SizedBox(height: 6),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: earned ? const Color(0xFF3D2B1F) : Colors.grey[400])),
          Text(sublabel,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, color: Colors.grey[500])),
        ],
      ),
    );
  }
}