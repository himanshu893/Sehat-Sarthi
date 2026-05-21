import 'package:flutter/material.dart';
import '../lib2/main.dart' as lib2;

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Services are initialized globally in main.dart
    return const lib2.MyHomePage(title: 'Sarthi');
  }
}
