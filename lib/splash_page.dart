import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'codeforces_page.dart';
import 'login_page.dart';
import 'navigation/bottom_nav.dart';
import 'theme/app_theme.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  double _progressValue = 0.0;
  String _loadingText = "Initializing...";

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    _startLoadingProcess();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startLoadingProcess() async {
    if (mounted) setState(() => _progressValue = 0.3);
    await Future.delayed(const Duration(milliseconds: 250));

    if (mounted) {
      setState(() {
        _progressValue = 0.65;
        _loadingText = "Verifying Session...";
      });
    }

    // Warm problemset cache in background without blocking app launch
    unawaited(ApiService.fetchProblemSet().catchError((e) {
      debugPrint("Background problemset warmup error: $e");
      return <String, dynamic>{};
    }));

    final session = await ApiService.verifySession();

    if (mounted) {
      setState(() {
        _progressValue = 1.0;
        _loadingText = "Ready!";
      });
    }
    await Future.delayed(const Duration(milliseconds: 180));

    if (mounted) _checkLogin(session);
  }

  Future<void> _checkLogin(Map<String, dynamic> session) async {
    final prefs = await SharedPreferences.getInstance();
    final loggedIn = prefs.getBool("loggedIn") ?? false;
    final token = prefs.getString("auth_token");
    String? email = prefs.getString("email");
    String? handle = prefs.getString("handle");

    if (session["status"] == "ok") {
      email = (session["email"] as String?) ?? email;
      handle = (session["handle"] as String?) ?? handle;
      if (email != null) await prefs.setString("email", email);
      if (handle != null && handle.isNotEmpty) {
        await prefs.setString("handle", handle);
      }
    } else if (session["status"] == "unauthorized") {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }

    if (!mounted) return;

    if (loggedIn && email != null && token != null && token.isNotEmpty) {
      final resolvedEmail = email;
      final resolvedHandle = handle;
      if (resolvedHandle != null && resolvedHandle.isNotEmpty) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                MainScaffold(handle: resolvedHandle, email: resolvedEmail),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => CodeforcesPage(email: resolvedEmail),
          ),
        );
      }
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _animation,
              builder: (context, _) {
                final v = _animation.value;
                return Container(
                  height: 112,
                  width: 112,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.accent, Color(0xFF4F39E8)],
                    ),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accent
                            .withValues(alpha: 0.25 + (0.25 * v)),
                        blurRadius: 24 + (14 * v),
                        spreadRadius: 1 + (2 * v),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      "CP",
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1.5,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 36),
            const Text(
              "CP Mentor AI",
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
                letterSpacing: -0.7,
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: 240,
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _progressValue,
                      minHeight: 7,
                      backgroundColor: AppTheme.surface,
                      color: AppTheme.accent,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _loadingText,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
