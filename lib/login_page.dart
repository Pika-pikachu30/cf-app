import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'codeforces_page.dart';
import 'navigation/bottom_nav.dart';
import 'register_page.dart';
import 'theme/app_theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void handleLogin() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Please enter both email and password"),
            backgroundColor: AppTheme.danger,
          ),
        );
      return;
    }

    setState(() => loading = true);

    final result = await ApiService.login(email, password);

    if (!mounted) return;
    setState(() => loading = false);

    if (result["ok"] != true) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(result["error"]?.toString() ?? "Login failed"),
            backgroundColor: AppTheme.danger,
          ),
        );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final savedEmail = (result["email"] as String?) ?? email;
    await prefs.setBool("loggedIn", true);
    await prefs.setString("email", savedEmail);

    final String? handle = result["handle"] as String?;

    if (!mounted) return;

    if (handle != null && handle.isNotEmpty) {
      await prefs.setString("handle", handle);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MainScaffold(handle: handle, email: savedEmail),
        ),
      );
    } else {
      await prefs.remove("handle");
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => CodeforcesPage(email: savedEmail)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: AppTheme.accent.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(
                    Icons.terminal_rounded,
                    size: 42,
                    color: AppTheme.accentSoft,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  "Welcome Back",
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.7,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Sign in to your CP Mentor AI workspace",
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 15.5),
                ),
                const SizedBox(height: 36),
                AppTextField(
                  controller: emailController,
                  hintText: "Email Address",
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: passwordController,
                  hintText: "Password",
                  icon: Icons.lock_outline_rounded,
                  obscureText: true,
                  onSubmitted: (_) => loading ? null : handleLogin(),
                ),
                const SizedBox(height: 28),
                PrimaryButton(
                  onTap: loading ? null : handleLogin,
                  child: loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          "LOGIN",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 1.1,
                          ),
                        ),
                ),
                const SizedBox(height: 20),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterPage()),
                    );
                  },
                  child: RichText(
                    text: const TextSpan(
                      text: "Don't have an account? ",
                      style: TextStyle(
                        fontFamily: AppTheme.fontSans,
                        fontSize: 15,
                        color: AppTheme.textSecondary,
                      ),
                      children: [
                        TextSpan(
                          text: "Register",
                          style: TextStyle(
                            fontFamily: AppTheme.fontSans,
                            fontSize: 15,
                            color: AppTheme.accentSoft,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
