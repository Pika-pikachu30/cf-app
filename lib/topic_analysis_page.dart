import 'package:flutter/material.dart';
import 'services/cf_repository.dart';
import 'theme/app_theme.dart';

enum _TopicSort { practiced, lowestMastery, highestMastery, hardestAvg }

class TopicAnalysisPage extends StatefulWidget {
  final String handle;
  final bool embedded;

  const TopicAnalysisPage({
    super.key,
    required this.handle,
    this.embedded = false,
  });

  @override
  State<TopicAnalysisPage> createState() => _TopicAnalysisPageState();
}

class _TopicAnalysisPageState extends State<TopicAnalysisPage> {
  bool loading = true;
  CfProfileData? profile;
  _TopicSort _sort = _TopicSort.practiced;
  bool _hideUnproven = false;
  DateTime? _selectedDay;
  final ScrollController _heatmapScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    CfRepository.version.addListener(_onRepoUpdate);
    _loadData();
  }

  @override
  void dispose() {
    CfRepository.version.removeListener(_onRepoUpdate);
    _heatmapScroll.dispose();
    super.dispose();
  }

  void _onRepoUpdate() {
    final cached = CfRepository.getCached(widget.handle);
    if (cached != null && mounted) {
      setState(() {
        profile = cached;
        loading = false;
      });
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
      });
      // Scroll heatmap to present day (far right)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_heatmapScroll.hasClients) {
          _heatmapScroll.jumpTo(_heatmapScroll.position.maxScrollExtent);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  List<TopicMastery> _sortedTopics(List<TopicMastery> raw) {
    final list = _hideUnproven
        ? raw.where((t) => t.uniqueSolved >= 3).toList()
        : List<TopicMastery>.from(raw);
    switch (_sort) {
      case _TopicSort.practiced:
        list.sort((a, b) => b.uniqueAttempted.compareTo(a.uniqueAttempted));
      case _TopicSort.lowestMastery:
        list.sort((a, b) => a.masteryScore.compareTo(b.masteryScore));
      case _TopicSort.highestMastery:
        list.sort((a, b) => b.masteryScore.compareTo(a.masteryScore));
      case _TopicSort.hardestAvg:
        list.sort((a, b) => b.avgDifficulty.compareTo(a.avgDifficulty));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final body = loading && profile == null
        ? const Center(child: CircularProgressIndicator(color: AppTheme.accent))
        : profile == null
            ? EmptyStateView(
                icon: Icons.analytics_outlined,
                title: "No Topic Data",
                subtitle: "Could not fetch submissions for ${widget.handle}.",
                action: ElevatedButton(
                  onPressed: () => _loadData(forceRefresh: true),
                  child: const Text("Retry"),
                ),
              )
            : RefreshIndicator(
                color: AppTheme.accent,
                backgroundColor: AppTheme.surface,
                onRefresh: () => _loadData(forceRefresh: true),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
                  children: [
                    _buildHeatmapCard(profile!),
                    const SizedBox(height: 24),
                    SectionHeader(
                      title: "Topic Mastery",
                      trailing: IconButton(
                        tooltip: "How Mastery is calculated",
                        icon: const Icon(Icons.info_outline_rounded,
                            size: 20, color: AppTheme.textSecondary),
                        onPressed: _showMasteryInfo,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildSortRow(),
                    const SizedBox(height: 14),
                    ..._buildTopicCards(profile!),
                  ],
                ),
              );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text("Topic Analysis")),
      body: body,
    );
  }

  void _showMasteryInfo() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTheme.border),
        ),
        title: const Text("Topic Mastery",
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          "Combines unique problems solved (volume), Bayesian solve reliability, and difficulty solved vs your rating.\n\nTopics with fewer than 3 solved problems stay marked 'Unproven' so 1 easy solve never scores 100%.",
          style: TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 14.5,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Got it",
                style: TextStyle(color: AppTheme.accentSoft)),
          ),
        ],
      ),
    );
  }

  Widget _buildSortRow() {
    Widget chip(String label, _TopicSort sort) {
      final selected = _sort == sort;
      return ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 13)),
        selected: selected,
        selectedColor: AppTheme.accent.withValues(alpha: 0.25),
        backgroundColor: AppTheme.surface,
        side: BorderSide(
          color: selected ? AppTheme.accent : AppTheme.border,
        ),
        labelStyle: TextStyle(
          color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
        onSelected: (_) => setState(() => _sort = sort),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip("Most Practiced", _TopicSort.practiced),
          const SizedBox(width: 8),
          chip("Highest Mastery", _TopicSort.highestMastery),
          const SizedBox(width: 8),
          chip("Lowest Mastery", _TopicSort.lowestMastery),
          const SizedBox(width: 8),
          chip("Hardest Avg", _TopicSort.hardestAvg),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text("Hide Unproven (<3)",
                style: TextStyle(fontSize: 13)),
            selected: _hideUnproven,
            selectedColor: AppTheme.cyan.withValues(alpha: 0.2),
            backgroundColor: AppTheme.surface,
            side: BorderSide(
              color: _hideUnproven ? AppTheme.cyan : AppTheme.border,
            ),
            onSelected: (v) => setState(() => _hideUnproven = v),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTopicCards(CfProfileData p) {
    final topics = _sortedTopics(p.topicStats);
    if (topics.isEmpty) {
      return [
        const AppCard(
          child: EmptyStateView(
            icon: Icons.filter_alt_off_rounded,
            title: "No Matching Topics",
            subtitle: "Try disabling the 'Hide Unproven' filter or solve more tagged problems.",
          ),
        ),
      ];
    }
    return topics.map(_buildTopicCard).toList();
  }

  Widget _buildTopicCard(TopicMastery t) {
    final tierColor = AppTheme.masteryColor(t.masteryLevel);
    final isUnproven = t.masteryLevel == 'Unproven';
    final scoreFraction = (t.masteryScore / 100.0).clamp(0.0, 1.0);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.tag.toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tierColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  isUnproven
                      ? "Unproven"
                      : "${t.masteryLevel} · ${t.masteryScore.round()}",
                  style: AppTheme.mono(
                    color: tierColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: scoreFraction,
              minHeight: 9,
              backgroundColor: AppTheme.bg,
              color: tierColor,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _miniStat(
                "Solved",
                "${t.uniqueSolved}/${t.uniqueAttempted}",
                AppTheme.textPrimary,
              ),
              _miniStat(
                "Avg Diff",
                t.avgDifficulty == 0 ? "—" : "${t.avgDifficulty}",
                t.avgDifficulty == 0
                    ? AppTheme.textMuted
                    : AppTheme.ratingColor(t.avgDifficulty),
              ),
              _miniStat(
                "Peak",
                t.maxDifficulty == 0 ? "—" : "${t.maxDifficulty}",
                t.maxDifficulty == 0
                    ? AppTheme.textMuted
                    : AppTheme.ratingColor(t.maxDifficulty),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
              color: AppTheme.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: AppTheme.mono(
            color: valueColor,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _buildHeatmapCard(CfProfileData p) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Align grid cleanly to Monday..Sunday rows (weekday 1..7) including TODAY
    final rawStart = today.subtract(const Duration(days: 364));
    final alignedStart =
        rawStart.subtract(Duration(days: rawStart.weekday - 1));
    final totalDays = today.difference(alignedStart).inDays + 1;
    final weeks = (totalDays / 7).ceil();

    final selectedActivity =
        _selectedDay != null ? p.dailyActivity[_selectedDay!] : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Activity",
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.local_fire_department_rounded,
                        size: 16, color: AppTheme.accentSoft),
                    const SizedBox(width: 5),
                    Text(
                      "${p.currentStreak}d streak",
                      style: AppTheme.mono(
                        color: AppTheme.accentSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 18, right: 8),
                child: Column(
                  children: [
                    _DayLabel("M"),
                    _DayLabel(""),
                    _DayLabel("W"),
                    _DayLabel(""),
                    _DayLabel("F"),
                    _DayLabel(""),
                    _DayLabel("S"),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _heatmapScroll,
                  scrollDirection: Axis.horizontal,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(weeks, (w) {
                          final weekStart =
                              alignedStart.add(Duration(days: w * 7));
                          final prevWeekStart =
                              alignedStart.add(Duration(days: (w - 1) * 7));
                          final showMonth =
                              w == 0 || weekStart.month != prevWeekStart.month;
                          return SizedBox(
                            width: 19,
                            height: 18,
                            child: showMonth
                                ? Text(
                                    _monthAbbr(weekStart.month),
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.visible,
                                    softWrap: false,
                                  )
                                : null,
                          );
                        }),
                      ),
                      Row(
                        children: List.generate(weeks, (w) {
                          return Column(
                            children: List.generate(7, (d) {
                              final date =
                                  alignedStart.add(Duration(days: w * 7 + d));
                              final isFuture = date.isAfter(today);
                              final act = p.dailyActivity[date];
                              final count = act?.uniqueSolved ?? 0;
                              final subs = act?.totalSubmissions ?? 0;
                              final isSelected = _selectedDay == date;

                              return GestureDetector(
                                onTap: isFuture
                                    ? null
                                    : () => setState(() => _selectedDay = date),
                                child: Container(
                                  width: 15,
                                  height: 15,
                                  margin: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: isFuture
                                        ? Colors.transparent
                                        : _heatColor(count, subs),
                                    borderRadius: BorderRadius.circular(4),
                                    border: isSelected
                                        ? Border.all(
                                            color: Colors.white, width: 1.8)
                                        : (date == today
                                            ? Border.all(
                                                color: AppTheme.cyan
                                                    .withValues(alpha: 0.75),
                                                width: 1.2)
                                            : null),
                                  ),
                                ),
                              );
                            }),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _selectedDay == null
                      ? "Best ${p.longestStreak}d · Today ${p.solvedToday}"
                      : "${_formatDate(_selectedDay!)} · ${selectedActivity?.uniqueSolved ?? 0} solved",
                  style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Row(
                children: [
                  const Text("Less ",
                      style:
                          TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                  _legendDot(AppTheme.bg),
                  _legendDot(const Color(0xFF231F47)),
                  _legendDot(const Color(0xFF423A8A)),
                  _legendDot(AppTheme.accent),
                  _legendDot(AppTheme.accentSoft),
                  const Text(" More",
                      style:
                          TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color c) => Container(
        width: 10,
        height: 10,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(2.5),
        ),
      );

  Color _heatColor(int solved, int subs) {
    if (subs == 0) return AppTheme.bg;
    if (solved == 0) return const Color(0xFF231F47);
    if (solved == 1) return const Color(0xFF423A8A);
    if (solved <= 3) return const Color(0xFF6053C9);
    if (solved <= 5) return AppTheme.accent;
    return AppTheme.accentSoft;
  }

  String _monthAbbr(int m) => const [
        '',
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec'
      ][m];

  String _formatDate(DateTime d) => "${_monthAbbr(d.month)} ${d.day}, ${d.year}";
}

class _DayLabel extends StatelessWidget {
  final String text;
  const _DayLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 19,
      width: 16,
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
