import 'profile_setup_page.dart';
import '../widgets/art.dart';
import '../widgets/signup_decor.dart';
import '../widgets/animaru.dart';
import '../widgets/animaru_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'terms_page.dart';
import 'privacy_page.dart';
import '../services/legal_info.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  bool _isAgeConfirmed = false;

  // あにまるのふきだしと気持ち（入力に合わせて変わる）
  final _passFocus = FocusNode();
  final _confirmFocus = FocusNode();
  String _guideMsg = 'はじめまして、あにまるだよ！\nまずはアカウントを作ろう';
  AnimaruMood _guideMood = AnimaruMood.normal;

  @override
  void initState() {
    super.initState();
    _emailCtrl.addListener(_updateGuide);
    _passFocus.addListener(_updateGuide);
    _confirmFocus.addListener(_updateGuide);
    _passCtrl.addListener(_updateGuide);
    _confirmPassCtrl.addListener(_updateGuide);
  }

  void _say(String msg, AnimaruMood mood) {
    if (msg == _guideMsg && mood == _guideMood) return;
    setState(() {
      _guideMsg = msg;
      _guideMood = mood;
    });
  }

  void _updateGuide() {
    if (_passFocus.hasFocus || _confirmFocus.hasFocus) {
      if (_confirmFocus.hasFocus &&
          _confirmPassCtrl.text.isNotEmpty &&
          _confirmPassCtrl.text == _passCtrl.text) {
        _say('パスワード、ぴったり同じだよ！\n（見てないけどね）', AnimaruMood.shy);
      } else {
        _say('パスワードは見ないようにしてるよ…！\n6文字以上でね', AnimaruMood.shy);
      }
      return;
    }
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      _say('はじめまして、あにまるだよ！\nまずはアカウントを作ろう', AnimaruMood.normal);
    } else if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _say('いいメールアドレス！\nつぎはパスワードを決めよう', AnimaruMood.happy);
    } else {
      _say('メールアドレスを入れてね。\n「@」も忘れずに', AnimaruMood.normal);
    }
  }

  // うまくいかなかったとき：あにまるがしょんぼりして教えてくれる
  void _oops(String msg) {
    _say(msg, AnimaruMood.sad);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg.replaceAll('\n', '')), backgroundColor: Colors.red),
    );
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    _passFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _register() async {
    FocusScope.of(context).unfocus();
    if (_emailCtrl.text.isEmpty || _passCtrl.text.isEmpty || _confirmPassCtrl.text.isEmpty) {
      _oops('まだ入っていないところがあるよ。\n全部入れてね');
      return;
    }

    if (_passCtrl.text != _confirmPassCtrl.text) {
      _oops('パスワードが2つで\nちがうみたい…');
      return;
    }

    if (_passCtrl.text.length < 6) {
      _oops('パスワードは\n6文字以上にしてね');
      return;
    }

    if (!_isAgeConfirmed) {
      _oops('利用規約とプライバシーポリシーに\n同意してね');
      return;
    }


    setState(() => _isLoading = true);

    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text.trim(),
      );
      // 登録できたら、スマホに「パスワードを保存しますか」と聞いてもらう
      TextInput.finishAutofillContext();
      await _recordConsent(cred.user?.uid);
      if (mounted) {
        Navigator.pushReplacement(context, signupRoute(const ProfileSetupPage()));
      }
    } on FirebaseAuthException catch (e) {
      String message = '登録に失敗しました';
      if (e.code == 'email-already-in-use') message = 'このメールアドレスは既に登録されています。ログイン画面からお進みください';
      if (e.code == 'invalid-email') message = 'メールアドレスの形式が正しくありません';
      if (e.code == 'weak-password') message = 'パスワードが弱すぎます';

      if (mounted) _oops(message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 同意した版と日時を、本人しか読めない場所に記録する（失敗しても、登録は続ける）
  Future<void> _recordConsent(String? uid) async {
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc('consent')
          .set({
        'termsVersion': LegalInfo.version,
        'agreedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('同意の記録エラー: $e');
    }
  }

  Widget _legalLink(String label, Widget page) {
    return GestureDetector(
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => page)),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          color: Color(0xFFE8845A),
          fontWeight: FontWeight.bold,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFF5F3),
      body: SingleChildScrollView(
        child: Column(
          children: [
            SignupHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 70, height: 70,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10, offset: const Offset(0, 4),
                      )],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset('assets/images/app_icon.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Center(
                          child: ArtIcon('🐾', size: 36),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('AniMatch',
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white)),
                  const Text('Find Your Wild Connection',
                      style: TextStyle(fontSize: 13, color: Colors.white70)),
                  const SizedBox(height: 18),
                  AnimaruGuide(
                    step: 0,
                    message: _guideMsg,
                    mood: _guideMood,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: AutofillGroup(child: StaggerColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('新規登録',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  const Text('アカウントを作成してください',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email, AutofillHints.username],
                    decoration: InputDecoration(
                      labelText: 'メールアドレス',
                      prefixIcon: const Icon(Icons.email_outlined, color: Color(0xFFE8A598)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFE8A598)),
                      ),
                      filled: true, fillColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passCtrl,
                    focusNode: _passFocus,
                    obscureText: _obscurePassword,
                    // スマホが強いパスワードを考えて、保存してくれる
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'パスワード（6文字以上）',
                      prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFFE8A598)),
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFE8A598)),
                      ),
                      filled: true, fillColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _confirmPassCtrl,
                    focusNode: _confirmFocus,
                    obscureText: _obscureConfirm,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'パスワード確認',
                      prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFFE8A598)),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility, color: Colors.grey),
                        onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFE8A598)),
                      ),
                      filled: true, fillColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Checkbox(
                        value: _isAgeConfirmed,
                        onChanged: (val) {
                          setState(() => _isAgeConfirmed = val ?? false);
                          if (_isAgeConfirmed) {
                            _say('ありがとう！\nあとは「登録する」を押すだけ', AnimaruMood.happy);
                          }
                        },
                        activeColor: const Color(0xFFE8845A),
                      ),
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _legalLink('利用規約', const TermsPage()),
                            const Text('と',
                                style: TextStyle(
                                    fontSize: 13, color: Color(0xFF3D2B1F))),
                            _legalLink(
                                'プライバシーポリシー', const PrivacyPage()),
                            const Text('に同意します',
                                style: TextStyle(
                                    fontSize: 13, color: Color(0xFF3D2B1F))),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 12, right: 4),
                    child: Text(
                      '13歳未満の方はご利用いただけません。18歳未満の方は、保護者の方の同意を得てご利用ください。',
                      style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.5),
                    ),
                  ),

                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _register,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE8845A),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('登録する', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('ログインに戻る',
                          style: TextStyle(color: Color(0xFFE8845A))),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              )),
            ),
          ],
        ),
      ),
    );
  }
}