import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'login_page.dart';
import 'navigation/bottom_nav.dart';
import 'services/cf_repository.dart';
import 'theme/app_theme.dart';

class CodeforcesPage extends StatefulWidget {
  final String email;
  const CodeforcesPage({super.key, required this.email});

  @override
  State<CodeforcesPage> createState() => _CodeforcesPageState();
}

class _CodeforcesPageState extends State<CodeforcesPage> {
  final handleController = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    handleController.dispose();
    super.dispose();
  }

  void verifyHandle() async {
    final enteredHandle = handleController.text.trim();
    if (enteredHandle.isEmpty) return;

    setState(() => loading = true);
    final userData = await ApiService.fetchCodeforcesUser(enteredHandle);
    if (!mounted) return;
    setState(() => loading = false);

    if (userData == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Codeforces handle not found"),
            backgroundColor: AppTheme.danger,
          ),
        );
      return;
    }

    final canonicalHandle = (userData['handle'] as String?) ?? enteredHandle;
    final rating = (userData['rating'] as num?)?.toInt();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        title: const Text(
          "Confirm Codeforces Profile",
          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text("Handle: ",
                    style: TextStyle(color: AppTheme.textSecondary)),
                Text(
                  canonicalHandle,
                  style: TextStyle(
                    color: AppTheme.ratingColor(rating),
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text("Rank: ",
                    style: TextStyle(color: AppTheme.textSecondary)),
                RatingBadge(
                  rating: rating,
                  label: rating != null
                      ? "$rating · ${AppTheme.rankTitle(rating)}"
                      : "Unrated",
                  fontSize: 13.5,
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel",
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(context);

              setState(() => loading = true);
              final saveRes = await ApiService.saveHandle(canonicalHandle);
              if (!mounted) return;
              setState(() => loading = false);

              if (saveRes['ok'] != true) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(saveRes['error']?.toString() ??
                          "Failed to save handle on server"),
                      backgroundColor: AppTheme.danger,
                    ),
                  );
                return;
              }

              final prefs = await SharedPreferences.getInstance();
              await prefs.setString("handle", canonicalHandle);
              CfRepository.invalidate();

              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => MainScaffold(
                    handle: canonicalHandle,
                    email: widget.email,
                  ),
                ),
              );
            },
            child: const Text("Confirm"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Connect Profile"),
        actions: [
          IconButton(
            tooltip: "Logout",
            icon: const Icon(Icons.logout_rounded, color: AppTheme.textSecondary),
            onPressed: () async {
              await ApiService.logout();
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: AppTheme.accent.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(Icons.link_rounded,
                      size: 44, color: AppTheme.accentSoft),
                ),
                const SizedBox(height: 24),
                const Text(
                  "Link Codeforces",
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Enter your handle to get started",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 32),
                AppTextField(
                  controller: handleController,
                  hintText: "Codeforces Handle (e.g. tourist)",
                  icon: Icons.person_search_rounded,
                  onSubmitted: (_) => loading ? null : verifyHandle(),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  onTap: loading ? null : verifyHandle,
                  child: loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Text(
                          "VERIFY & SAVE",
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 1.1,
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
