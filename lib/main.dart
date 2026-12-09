import 'package:flutter/material.dart';
import 'services/private_account.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'dart:ui';
import 'pages/pet_profile_view.dart';
import 'pages/event_hub_page.dart' show MeetBoardPage;
import 'pages/hiroba_data.dart';
import 'pages/hiroba_room_page.dart';
import 'pages/animal_park.dart';
import 'pages/event_extras.dart' show EventExtrasPreview;
import 'pages/splash_page.dart';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
}

Future<void> _setupPushNotifications() async {
  final messaging = FirebaseMessaging.instance;

  await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  final token = await messaging.getToken();
  final user = FirebaseAuth.instance.currentUser;

  if (token != null && user != null) {
    await PrivateAccount.saveFcmToken(user.uid, token);
  }

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('📩 通知を受信: ${message.notification?.title}');
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: "AIzaSyAOX2iDulFwGpsnILKyQMES5K1kIz0xk98",
        authDomain: "animatch-9d840.firebaseapp.com",
        projectId: "animatch-9d840",
        storageBucket: "animatch-9d840.firebasestorage.app",
        messagingSenderId: "807134009565",
        appId: "1:807134009565:web:dc05ec22cc5714398ca334",
        measurementId: "G-VNMQ4CVW01",
      ),
    );
  } else {
    await Firebase.initializeApp();
  }

  if (!kIsWeb) {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  runApp(const MyApp());
}

// テスト用のページだけで使える、公園のお試し表示（?preview=park / ?preview=scene）
final String? _preview =
    kIsWeb && parkPreviewAllowed ? Uri.base.queryParameters['preview'] : null;

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AniMatch',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ja'),
      ],
      locale: const Locale('ja'),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFE8845A)),
        useMaterial3: true,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
      ),
      home: _preview == 'park'
          ? const AnimalParkPage(preview: true)
          : _preview == 'scene'
              ? const ParkScenePreview()
              : _preview == 'meet'
                  ? const MeetBoardPage(preview: true)
                  : _preview == 'extras'
                  ? const EventExtrasPreview()
                  : _preview == 'room'
                  ? _roomPreview()
                  : _preview == 'profile'
                  ? const ProfilePreviewPage()
                  : const SplashPage(),
    );
  }
}

// テスト用：?preview=room&kind=challenge|talk|photo|fes
Widget _roomPreview() {
  final kind = Uri.base.queryParameters['kind'] ?? 'challenge';
  final ev = sampleEventOfKind(kind, DateTime.now());
  if (ev == null) return HirobaRoomPage(room: animalGroups.first.room, preview: true);
  return HirobaRoomPage(room: ev.room, preview: true, previewEvent: ev);
}
