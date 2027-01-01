import 'package:flutter/material.dart';
import '../contest_analysis_page.dart';
import '../services/cf_repository.dart';
import '../settings/settings_page.dart';
import '../theme/app_theme.dart';
import 'activity_list.dart';
import 'rating_chart.dart';
import 'rating_predictor_widget.dart';
import 'stats_card.dart';

class DashboardPage extends StatefulWidget {
  final String handle;
  final String email;

  const DashboardPage({
    super.key,
    required this.handle,
    required this.email,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool loading = true;
  String? error;
  CfProfileData? profile;

  @override
  void initState() {
    super.initState();
    CfRepository.version.addListener(_onRepoUpdate);
    _loadData();
  }

  @override
  void dispose() {
    CfRepository.version.removeListener(_onRepoUpdate);
    super.dispose();
  }

  void _onRepoUpdate() {
    final cached = CfRepository.getCached(widget.handle);
    if (cached != null && mounted) {
      setState(() {
        profile = cached;
        loading = false;
      });
    } else if (mounted) {
      _loadData();
    }
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    try {
      final data =
          await CfRepository.load(widget.handle, forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        profile = data;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = "Could not load Codeforces data. Pull down to retry.";
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading && profile == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.accent),
        ),
      );
    }

    if (profile == null) {
      return Scaffold(
        body: EmptyStateView(
          icon: Icons.cloud_off_rounded,
          title: "Failed to Load Profile",
          subtitle: error ?? "Check your internet connection and try again.",
          action: ElevatedButton(
            onPressed: () {
              setState(() => loading = true);
              _loadData(forceRefresh: true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
            ),
            child: const Text("Retry"),
          ),
        ),
      );
    }

    final p = profile!;
    final lastContest = p.lastContest;
    final lastDelta = lastContest != null
        ? ((lastContest['newRating'] as num).toInt() -
            (lastContest['oldRating'] as num).toInt())
        : null;

    final recentItems = p.submissions.take(10).map<Map<String, dynamic>>((s) {
      final prob = s['problem'] as Map? ?? {};
      return {
        'contestId': prob['contestId'],
        'index': prob['index'],
        'name': prob['name'],
        'rating': prob['rating'],
        'tags': prob['tags'] ?? const [],
        'verdict': s['verdict'],
        'creationTimeSeconds': s['creationTimeSeconds'],
      };
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("CP Mentor"),
        actions: [
          IconButton(
            tooltip: "Refresh",
            icon: const Icon(Icons.refresh_rounded, size: 22),
            onPressed: () => _loadData(forceRefresh: true),
          ),
          IconButton(
            tooltip: "Settings",
            icon: const Icon(Icons.settings_outlined, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SettingsPage(email: widget.email, handle: widget.handle),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.accent,
        backgroundColor: AppTheme.surface,
        onRefresh: () => _loadData(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildProfileHero(p),
              const SizedBox(height: 16),

              // 2x2 KPI Grid (unified single theme; semantic color only on delta)
              Row(
                children: [
                  Expanded(
                    child: StatsCard(
                      title: "Solved",
                      value: "${p.uniqueSolvedCount}",
                      subtitle: p.solvedToday > 0 ? "+${p.solvedToday} today" : null,
                      icon: Icons.check_circle_outline_rounded,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: StatsCard(
                      title: "Rating",
                      value: p.rating?.toString() ?? "Unrated",
                      subtitle:
                          p.maxRating != null ? "Peak ${p.maxRating}" : null,
                      icon: Icons.emoji_events_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: StatsCard(
                      title: "Streak",
                      value: "${p.currentStreak}d",
                      subtitle: "Best ${p.longestStreak}d",
                      icon: Icons.local_fire_department_rounded,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: StatsCard(
                      title: "Last Round",
                      value: lastDelta != null
                          ? "${lastDelta >= 0 ? '+' : ''}$lastDelta"
                          : "—",
                      subtitle: lastContest != null
                          ? "#${lastContest['rank']}"
                          : null,
                      icon: Icons.insights_rounded,
                      valueColor: lastDelta == null
                          ? AppTheme.textSecondary
                          : (lastDelta >= 0
                              ? AppTheme.success
                              : AppTheme.danger),
                      onTap: lastContest == null
                          ? null
                          : () => _openContestAnalysis(lastContest),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Unified FFT Rating Predictor
              RatingPredictorWidget(
                handle: widget.handle,
                initialRating: p.rating,
              ),

              const SizedBox(height: 24),

              // Interactive Rating Distribution Bar Chart
              RatingChart(data: p.ratingDistribution),

              const SizedBox(height: 24),

              // Last Contest Spotlight Card
              if (lastContest != null) ...[
                _buildLastContestCard(lastContest, lastDelta ?? 0),
                const SizedBox(height: 24),
              ],

              // Honest Topic Mastery Highlights
              if (p.weakestTopics.isNotEmpty || p.strongestTopics.isNotEmpty) ...[
                _buildTopicsSummaryCard(p),
                const SizedBox(height: 24),
              ],

              // Recent Activity (Tappable)
              ActivityList(items: recentItems),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHero(CfProfileData p) {
    final milestone = AppTheme.nextMilestone(p.rating);
    double progress = 1.0;
    String milestoneText = "Top Tier Achieved";
    if (milestone != null) {
      final cur = p.rating ?? 0;
      final prevTier = milestone.target <= 1200
          ? 0
          : (milestone.target == 1400
              ? 1200
              : (milestone.target == 1600
                  ? 1400
                  : (milestone.target == 1900
                      ? 1600
                      : (milestone.target == 2100
                          ? 1900
                          : (milestone.target == 2300
                              ? 2100
                              : (milestone.target == 2400
                                  ? 2300
                                  : (milestone.target == 2600 ? 2400 : 2600)))))));
      final span = (milestone.target - prevTier).clamp(1, 1200);
      progress = ((cur - prevTier) / span).clamp(0.0, 1.0);
      final remaining = milestone.target - cur;
      milestoneText = "$remaining pts to ${milestone.title}";
    }

    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.accent.withValues(alpha: 0.16),
                  border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.6), width: 2),
                ),
                child: Text(
                  p.handle.isNotEmpty ? p.handle[0].toUpperCase() : "?",
                  style: const TextStyle(
                    color: AppTheme.accentSoft,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.handle,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "${AppTheme.rankTitle(p.rating)} · ${p.ratingHistory.length} rounds",
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              RatingBadge(rating: p.rating, fontSize: 14),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                milestoneText,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                "${(progress * 100).round()}%",
                style: AppTheme.mono(
                  color: AppTheme.accentSoft,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppTheme.bg,
              color: AppTheme.accent,
            ),
          ),
        ],
      ),
    );
  }

  void _openContestAnalysis(Map<String, dynamic> contest) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContestAnalysisPage(
          handle: widget.handle,
          contestId: (contest['contestId'] as num).toInt(),
          contestName: (contest['contestName'] ?? 'Contest').toString(),
        ),
      ),
    );
  }

  Widget _buildLastContestCard(Map<String, dynamic> contest, int delta) {
    final color = delta >= 0 ? AppTheme.success : AppTheme.danger;
    return AppCard(
      onTap: () => _openContestAnalysis(contest),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              delta >= 0
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: AppTheme.accentSoft,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "LAST CONTEST",
                  style: TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  contest['contestName'].toString(),
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  "#${contest['rank']} · ${contest['oldRating']} → ${contest['newRating']}",
                  style: AppTheme.mono(
                      color: AppTheme.textSecondary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            "${delta >= 0 ? '+' : ''}$delta",
            style: AppTheme.mono(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopicsSummaryCard(CfProfileData p) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (p.weakestTopics.isNotEmpty) ...[
            const SectionHeader(title: "Focus Areas"),
            const SizedBox(height: 14),
            ...p.weakestTopics
                .map((t) => _buildTopicBar(t, AppTheme.textSecondary)),
          ],
          if (p.weakestTopics.isNotEmpty && p.strongestTopics.isNotEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
          if (p.strongestTopics.isNotEmpty) ...[
            const SectionHeader(title: "Top Topics"),
            const SizedBox(height: 14),
            ...p.strongestTopics
                .map((t) => _buildTopicBar(t, AppTheme.accent)),
          ],
        ],
      ),
    );
  }

  Widget _buildTopicBar(TopicMastery t, Color barColor) {
    final fraction = (t.masteryScore / 100.0).clamp(0.03, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.tag,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                "${t.uniqueSolved}/${t.uniqueAttempted} · ${t.masteryScore.round()}%",
                style: AppTheme.mono(
                  color: AppTheme.textSecondary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                Container(
                  height: 8,
                  width: constraints.maxWidth,
                  decoration: BoxDecoration(
                    color: AppTheme.bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  height: 8,
                  width: constraints.maxWidth * fraction,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
