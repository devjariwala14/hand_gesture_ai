import 'package:material_ui/material_ui.dart';

import '../gesture_recognition/screens/recognition_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'HandGesture AI',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFFE4EEE9), Color(0xFFF1EDE5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.waving_hand_rounded, size: 42),
                SizedBox(height: 18),
                Text(
                  'Communication without barriers',
                  style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 8),
                Text(
                  'Explore hand tracking and build toward ASL fingerspelling and sign recognition.',
                  style: TextStyle(fontSize: 15, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Get started',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(18),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE5EFEA),
                child: Icon(Icons.camera_alt_outlined),
              ),
              title: const Text(
                'Live hand tracking',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Open the camera and detect 21 landmarks per hand.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RecognitionScreen()),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              contentPadding: EdgeInsets.all(18),
              leading: CircleAvatar(
                backgroundColor: Color(0xFFF2EDE3),
                child: Icon(Icons.model_training_outlined),
              ),
              title: Text(
                'ASL classifier',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Coming next: train and download custom static and dynamic ASL models.',
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Prototype note: hand landmarks are not ASL translation. The custom ASL classifiers are a separate next milestone.',
            style: TextStyle(color: Colors.black54, height: 1.4),
          ),
        ],
      ),
    );
  }
}
