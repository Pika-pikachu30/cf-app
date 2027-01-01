import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'contest_analysis_page.dart';
import 'services/cf_repository.dart';
import 'theme/app_theme.dart';

class RatingProgressPage extends StatefulWidget {
  final String handle;
  final bool embedded;

  const RatingProgressPage({
    super.key,
    required this.handle,
    this.embedded = false,
  });

  @override
  State<RatingProgressPage> createState() => _RatingProgressPageState();
}

class _RatingProgressPageState extends State<RatingProgressPage> {
  bool loading = true;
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
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = loading && profile == null
        ? const Center(child: CircularProgressIndicator(color: AppTheme.accent))
        : profile == null || profile!.ratingHistory.isEmpty
            ? EmptyStateView(
                icon: Icons.timeline_rounded,
                title: "No Rated Contests Yet",
                subtitle:
                    "Participate in a rated Codeforces round and your rating journey & contest debriefs will appear here.",
                action: ElevatedButton(
                  onPressed: () => _loadData(forceRefresh: true),
                  child: const Text("Refresh"),
                ),
              )
            : RefreshIndicator(
                color: AppTheme.accent,
                backgroundColor: AppTheme.surface,
                onRefresh: () => _loadData(forceRefresh: true),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
                  children: [
                    _buildSummaryStrip(profile!),
                    const SizedBox(height: 16),
                    _buildRatingChartCard(profile!.ratingHistory),
                    const SizedBox(height: 22),
                    const SectionHeader(title: "Contests"),
                    const SizedBox(height: 12),
                    ...profile!.ratingHistory.reversed
                        .map((c) => _buildContestCard(c, profile!)),
                  ],
                ),
              );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text("Contest Timeline")),
      body: body,
    );
  }

  Widget _buildSummaryStrip(CfProfileData p) {
    final history = p.ratingHistory;
    int maxR = 0;
    int bestRank = 999999;
    int biggestGain = -9999;
    for (final c in history) {
      final nr = (c['newRating'] as num).toInt();
      final or = (c['oldRating'] as num).toInt();
      final rk = (c['rank'] as num).toInt();
      if (nr > maxR) maxR = nr;
      if (rk < bestRank) bestRank = rk;
      if (nr - or > biggestGain) biggestGain = nr - or;
    }

    Widget cell(String label, String val, Color color) {
      return Expanded(
        child: Column(
          children: [
            Text(
              val,
              style: AppTheme.mono(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      child: Row(
        children: [
          cell("Peak", "$maxR", AppTheme.textPrimary),
          cell("Contests", "${history.length}", AppTheme.textPrimary),
          cell("Best Rank", "#$bestRank", AppTheme.accentSoft),
          cell(
            "Best Gain",
            "${biggestGain >= 0 ? '+' : ''}$biggestGain",
            biggestGain >= 0 ? AppTheme.success : AppTheme.danger,
          ),
        ],
      ),
    );
  }

  Widget _buildRatingChartCard(List<dynamic> history) {
    final ratings =
        history.map((c) => (c['newRating'] as num).toDouble()).toList();
    final minVal = ratings.reduce(math.min);
    final maxVal = ratings.reduce(math.max);
    final minY = ((minVal - 150) / 100).floor() * 100.0;
    final maxY = ((maxVal + 150) / 100).ceil() * 100.0;

    final spots = List.generate(
      history.length,
      (i) => FlSpot(i.toDouble(), ratings[i]),
    );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 16, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: "Rating Journey"),
          const SizedBox(height: 18),
          SizedBox(
            height: 245,
            child: history.length < 2
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RatingBadge(
                          rating: ratings.first.round(),
                          label:
                              "${ratings.first.round()} · ${AppTheme.rankTitle(ratings.first.round())}",
                          fontSize: 15,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          "Complete 1 more rated contest to plot your trend line",
                          style: TextStyle(
                              color: AppTheme.textSecondary, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minY: minY,
                      maxY: maxY,
                      minX: 0,
                      maxX: (history.length - 1).toDouble(),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval:
                            math.max(100, ((maxY - minY) / 4).roundToDouble()),
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: AppTheme.border.withValues(alpha: 0.45),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: LineTouchData(
                        enabled: true,
                        touchTooltipData: LineTouchTooltipData(
                          tooltipBgColor: AppTheme.surfaceElevated,
                          tooltipRoundedRadius: 10,
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.map((spot) {
                              final idx = spot.x.toInt();
                              final c = history[idx];
                              final nr = (c['newRating'] as num).toInt();
                              final or = (c['oldRating'] as num).toInt();
                              final d = nr - or;
                              final ts = (c['ratingUpdateTimeSeconds'] as num?)
                                      ?.toInt() ??
                                  0;
                              final dt = DateTime.fromMillisecondsSinceEpoch(
                                  ts * 1000);
                              final shortName =
                                  (c['contestName'] ?? 'Contest').toString();
                              final clipped = shortName.length > 26
                                  ? '${shortName.substring(0, 25)}…'
                                  : shortName;
                              return LineTooltipItem(
                                "$clipped\n",
                                const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                children: [
                                  TextSpan(
                                    text:
                                        "$nr (${d >= 0 ? '+' : ''}$d) · #${c['rank']} · ${dt.month}/${dt.day}/${dt.year}",
                                    style: AppTheme.mono(
                                      color: AppTheme.ratingColor(nr),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              );
                            }).toList();
                          },
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 48,
                            interval: math.max(
                                100, ((maxY - minY) / 4).roundToDouble()),
                            getTitlesWidget: (val, meta) {
                              if (val == meta.max || val == meta.min) {
                                return const SizedBox.shrink();
                              }
                              return Text(
                                "${val.toInt()}",
                                style: AppTheme.mono(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            interval: math.max(
                                1, (history.length / 4).ceilToDouble()),
                            getTitlesWidget: (val, meta) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= history.length) {
                                return const SizedBox.shrink();
                              }
                              final ts = (history[idx]
                                          ['ratingUpdateTimeSeconds'] as num?)
                                      ?.toInt() ??
                                  0;
                              final dt = DateTime.fromMillisecondsSinceEpoch(
                                  ts * 1000);
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  "${dt.month}/${dt.year % 100}",
                                  style: AppTheme.mono(
                                    color: AppTheme.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: false,
                          color: AppTheme.accentSoft,
                          barWidth: 2.5,
                          dotData: FlDotData(
                            show: history.length <= 45,
                            getDotPainter: (spot, _, __, ___) {
                              return FlDotCirclePainter(
                                radius: 3.5,
                                color: AppTheme.accentSoft,
                                strokeWidth: 1.5,
                                strokeColor: AppTheme.bg,
                              );
                            },
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppTheme.accent.withValues(alpha: 0.22),
                                AppTheme.accent.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildContestCard(dynamic c, CfProfileData p) {
    final oldR = (c['oldRating'] as num).toInt();
    final newR = (c['newRating'] as num).toInt();
    final diff = newR - oldR;
    final contestId = (c['contestId'] as num).toInt();
    final contestName = (c['contestName'] ?? 'Contest $contestId').toString();
    final solvedLive = p.liveContestSolves[contestId] ?? [];
    final upsolved = p.contestUpsolves[contestId] ?? [];
    final deltaColor = diff >= 0 ? AppTheme.success : AppTheme.danger;

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ContestAnalysisPage(
              contestId: contestId,
              handle: widget.handle,
              contestName: contestName,
            ),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  contestName,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "${diff >= 0 ? '+' : ''}$diff",
                  style: AppTheme.mono(
                    color: deltaColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (solvedLive.isEmpty && upsolved.isEmpty)
            const Text(
              "No solves recorded",
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13.5),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...solvedLive.map(
                  (item) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.success.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                          color: AppTheme.success.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "${item['index']}",
                          style: AppTheme.mono(
                            color: AppTheme.success,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "${item['minutes']}m",
                          style: AppTheme.mono(
                            color: AppTheme.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ...upsolved.map(
                  (idx) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.cyan.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                          color: AppTheme.cyan.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      "↑ $idx",
                      style: AppTheme.mono(
                        color: AppTheme.cyan,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    "Rank #${c['rank']}  ·  ",
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 13.5),
                  ),
                  Text(
                    "$oldR → ",
                    style: AppTheme.mono(
                      color: AppTheme.ratingColor(oldR),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    "$newR",
                    style: AppTheme.mono(
                      color: AppTheme.ratingColor(newR),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const Row(
                children: [
                  Text(
                    "Debrief",
                    style: TextStyle(
                      color: AppTheme.accentSoft,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded,
                      size: 16, color: AppTheme.accentSoft),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
