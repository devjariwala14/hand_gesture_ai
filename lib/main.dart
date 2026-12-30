import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:hand_gesture_ai/features/gesture_recognition/screens/recognition_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MobileAds.instance.initialize();
  runApp(const HandGestureAiApp());
}

class HandGestureAiApp extends StatelessWidget {
  const HandGestureAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF7C9A92);
    return MaterialApp(
      title: 'HandGesture AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8F6),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFE8ECE9)),
          ),
        ),
      ),
      home: const RecognitionScreen(),
    );
  }
}
