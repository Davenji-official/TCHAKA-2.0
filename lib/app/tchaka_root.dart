import 'package:flutter/material.dart';

import 'app.dart';
import 'splash_screen.dart';

/// Runs instead of TchakaApp directly. Shows the splash for a fixed,
/// short delay, then swaps in the real app (with its own router/theme).
/// Supabase is already initialized by the time this runs (main.dart
/// awaits that first), so the swap never races AuthGate.
class TchakaRoot extends StatefulWidget {
  const TchakaRoot({super.key});

  @override
  State<TchakaRoot> createState() => _TchakaRootState();
}

class _TchakaRootState extends State<TchakaRoot> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();

    Future.delayed(const Duration(milliseconds: 1900), () {
      if (mounted) {
        setState(() {
          _showSplash = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SplashScreen(),
      );
    }

    return const TchakaApp();
  }
}
