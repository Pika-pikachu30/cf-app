import 'package:flutter/material.dart';
import '../ai_mentor_page.dart';
import '../dashboard/dashboard_page.dart';
import '../friends_comparison_page.dart';
import '../rating_progress_page.dart';
import '../recommendation_page.dart';
import '../settings/settings_page.dart';
import '../solved_problems_page.dart';
import '../theme/app_theme.dart';
import '../topic_analysis_page.dart';

class MainScaffold extends StatefulWidget {
  final String handle;
  final String email;

  const MainScaffold({
    super.key,
    required this.handle,
    required this.email,
  });

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _index = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      DashboardPage(handle: widget.handle, email: widget.email),
      _AnalyticsHub(handle: widget.handle, email: widget.email),
      _PracticeHub(handle: widget.handle, email: widget.email),
      AiMentorPage(handle: widget.handle),
      FriendsComparisonPage(handle: widget.handle, email: widget.email),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: _pages,
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(Icons.space_dashboard_rounded, "Home", 0),
              _navItem(Icons.insights_rounded, "Analytics", 1),
              _navItem(Icons.fitness_center_rounded, "Practice", 2),
              _navItem(Icons.psychology_rounded, "Mentor", 3),
              _navItem(Icons.groups_rounded, "Friends", 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int i) {
    final active = _index == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _index = i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.accent.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: active ? AppTheme.accentSoft : AppTheme.textMuted,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: active ? AppTheme.textPrimary : AppTheme.textMuted,
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalyticsHub extends StatelessWidget {
  final String handle;
  final String email;

  const _AnalyticsHub({required this.handle, required this.email});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Analytics"),
          actions: [
            IconButton(
              tooltip: "Settings",
              icon: const Icon(Icons.settings_outlined, size: 22),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(email: email, handle: handle),
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: TabBar(
                indicator: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.6)),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: AppTheme.textPrimary,
                unselectedLabelColor: AppTheme.textSecondary,
                labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14.5),
                tabs: const [
                  Tab(text: "Topics & Heatmap"),
                  Tab(text: "Contests & Rating"),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            TopicAnalysisPage(handle: handle, embedded: true),
            RatingProgressPage(handle: handle, embedded: true),
          ],
        ),
      ),
    );
  }
}

class _PracticeHub extends StatelessWidget {
  final String handle;
  final String email;

  const _PracticeHub({required this.handle, required this.email});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Practice"),
          actions: [
            IconButton(
              tooltip: "Settings",
              icon: const Icon(Icons.settings_outlined, size: 22),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(email: email, handle: handle),
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: TabBar(
                indicator: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.6)),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: AppTheme.textPrimary,
                unselectedLabelColor: AppTheme.textSecondary,
                labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14.5),
                tabs: const [
                  Tab(text: "For You & Upsolve"),
                  Tab(text: "Solved Archive"),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            RecommendationsPage(handle: handle, embedded: true),
            SolvedProblemsPage(handle: handle, embedded: true),
          ],
        ),
      ),
    );
  }
}
