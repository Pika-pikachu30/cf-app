import 'package:flutter/material.dart';
import '../api_service.dart';
import '../codeforces_page.dart';
import '../login_page.dart';
import '../theme/app_theme.dart';

class SettingsPage extends StatefulWidget {
  final String email;
  final String? handle;

  const SettingsPage({
    super.key,
    required this.email,
    this.handle,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _syncing = false;

  void _snack(String msg, {Color bg = AppTheme.accent}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: bg));
  }

  Future<void> _resync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    _snack("Re-syncing Codeforces profile & problem set...");
    final ok = await ApiService.resyncAllData(handle: widget.handle);
    if (!mounted) return;
    setState(() => _syncing = false);
    _snack(
      ok
          ? "Profile and problem set re-synced!"
          : "Re-sync partially failed. Check your connection.",
      bg: ok ? AppTheme.success : AppTheme.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Settings")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.account_circle_rounded,
                      color: AppTheme.accentSoft, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.handle ?? "No handle linked",
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.email,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _tile(
                  Icons.switch_account_rounded,
                  "Change Handle",
                  () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CodeforcesPage(email: widget.email),
                      ),
                      (_) => false,
                    );
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _tile(
                  Icons.sync_rounded,
                  _syncing ? "Syncing..." : "Re-sync Data",
                  _syncing ? null : _resync,
                  trailing: _syncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppTheme.accent),
                        )
                      : null,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _tile(
                  Icons.delete_outline_rounded,
                  "Clear Cache",
                  () async {
                    await ApiService.clearCache();
                    _snack("Cache cleared", bg: AppTheme.success);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: EdgeInsets.zero,
            borderColor: AppTheme.danger.withValues(alpha: 0.35),
            child: _tile(
              Icons.logout_rounded,
              "Logout",
              () async {
                await ApiService.logout();
                if (!context.mounted) return;
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (_) => false,
                );
              },
              danger: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    IconData icon,
    String title,
    VoidCallback? onTap, {
    bool danger = false,
    Widget? trailing,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      leading: Icon(
        icon,
        color: danger ? AppTheme.danger : AppTheme.accentSoft,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: danger ? AppTheme.danger : AppTheme.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
      ),
      trailing: trailing ??
          const Icon(Icons.chevron_right_rounded,
              size: 20, color: AppTheme.textMuted),
      onTap: onTap,
    );
  }
}
