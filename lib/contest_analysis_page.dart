import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'api_service.dart';
import 'problem_details_page.dart';
import 'services/cf_repository.dart';
import 'services/smooth_text_streamer.dart';
import 'theme/app_theme.dart';

class ContestAnalysisPage extends StatefulWidget {
  final String handle;
  final int contestId;
  final String contestName;

  const ContestAnalysisPage({
    super.key,
    required this.handle,
    required this.contestId,
    required this.contestName,
  });

  @override
  State<ContestAnalysisPage> createState() => _ContestAnalysisPageState();
}

class _ContestAnalysisPageState extends State<ContestAnalysisPage> {
  bool loading = true;
  bool loadingAi = true;
  bool streamingAi = false;
  ContestDebrief? debrief;
  String aiStrategy = '';
  String? error;
  SmoothTextStreamer? _strategyStreamer;

  @override
  void initState() {
    super.initState();
    _loadDebrief();
  }

  @override
  void dispose() {
    _strategyStreamer?.dispose();
    super.dispose();
  }

  void _startAiStrategyStream(ContestDebrief built) {
    _strategyStreamer?.dispose();
    setState(() {
      loadingAi = true;
      streamingAi = true;
      aiStrategy = '';
    });

    _strategyStreamer = SmoothTextStreamer(
      onUpdate: (visible) {
        if (!mounted) return;
        setState(() {
          aiStrategy = visible;
          loadingAi = false;
        });
      },
      onDone: (fullText) {
        if (!mounted) return;
        setState(() {
          aiStrategy =
              fullText.isNotEmpty ? fullText : "No strategy generated.";
          loadingAi = false;
          streamingAi = false;
        });
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          if (aiStrategy.isEmpty) {
            aiStrategy = err;
          }
          loadingAi = false;
          streamingAi = false;
        });
      },
    )..start(
        ApiService.streamAiContestStrategy(
          widget.handle,
          widget.contestId,
          precomputedAnalysis: built.aiAnalysisPayload,
        ),
      );
  }

  Future<void> _loadDebrief() async {
    try {
      final results = await Future.wait([
        CfRepository.load(widget.handle),
        ApiService.fetchContestProblems(widget.contestId),
      ]);

      final profile = results[0] as CfProfileData;
      final contestMeta = results[1]
          as ({List<Map<String, dynamic>> problems, int durationSeconds});

      final built = CfRepository.computeContestDebrief(
        contestId: widget.contestId,
        contestName: widget.contestName,
        submissions: profile.submissions,
        ratingHistory: profile.ratingHistory,
        contestProblems: contestMeta.problems,
        durationSeconds: contestMeta.durationSeconds,
      );

      if (!mounted) return;
      setState(() {
        debrief = built;
        loading = false;
      });

      // Stream AI tactical strategy smoothly without blocking contest stats
      _startAiStrategyStream(built);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = "Could not load contest debrief.";
        loading = false;
        loadingAi = false;
        streamingAi = false;
      });
    }
  }

  void _openProblem(ContestSolveRecord rec) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProblemDetailsPage(problem: rec.toProblemMap(widget.contestId)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.contestName,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.accent))
          : debrief == null
              ? EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: "Debrief Unavailable",
                  subtitle: error ?? "Please try again.",
                  action: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        loading = true;
                        loadingAi = true;
                      });
                      _loadDebrief();
                    },
                    child: const Text("Retry"),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeroSummary(debrief!),
                      const SizedBox(height: 16),
                      if (debrief!.recommendedUpsolve != null) ...[
                        _buildUpsolveBanner(debrief!.recommendedUpsolve!),
                        const SizedBox(height: 16),
                      ],
                      _buildPacingTimelineCard(debrief!),
                      const SizedBox(height: 18),
                      _buildProblemRoster(debrief!),
                      const SizedBox(height: 18),
                      _buildVerdictDonutCard(debrief!),
                      const SizedBox(height: 18),
                      _buildDeterministicTakeaways(debrief!),
                      const SizedBox(height: 18),
                      _buildAiDebriefCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeroSummary(ContestDebrief d) {
    final delta = d.delta;
    final deltaColor = delta == null
        ? AppTheme.textSecondary
        : (delta >= 0 ? AppTheme.success : AppTheme.danger);

    Widget kpi(String label, String val, Color color) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 11),
          decoration: BoxDecoration(
            color: AppTheme.bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.border.withValues(alpha: 0.65)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                val,
                style: AppTheme.mono(
                  color: color,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "RESULT",
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          d.rank != null ? "Rank #${d.rank}" : "Unrated / Practice",
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (d.oldRating != null && d.newRating != null)
                          RatingBadge(
                            rating: d.newRating,
                            label: "${d.oldRating} → ${d.newRating}",
                            fontSize: 13,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (delta != null)
                Text(
                  "${delta >= 0 ? '+' : ''}$delta",
                  style: AppTheme.mono(
                    color: deltaColor,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              kpi(
                "SOLVED",
                "${d.liveSolvedCount}/${d.problems.length}",
                AppTheme.textPrimary,
              ),
              const SizedBox(width: 8),
              kpi(
                "UPSOLVED",
                "+${d.upsolvedCount}",
                AppTheme.accentSoft,
              ),
              const SizedBox(width: 8),
              kpi(
                "PENALTY",
                "${d.totalWrongOnSolved}",
                AppTheme.textPrimary,
              ),
              const SizedBox(width: 8),
              kpi(
                "FIRST AC",
                d.firstSolveMinutes != null ? "${d.firstSolveMinutes}m" : "—",
                AppTheme.textPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpsolveBanner(ContestSolveRecord rec) {
    final detail = rec.liveAttempts > 0
        ? "${AppTheme.shortVerdict(rec.lastLiveVerdict)}${rec.failedOnTest != null ? ' #${rec.failedOnTest}' : ''} · ${rec.liveAttempts} tries"
        : "Next problem";

    return AppCard(
      onTap: () => _openProblem(rec),
      borderColor: AppTheme.accent.withValues(alpha: 0.4),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              rec.index,
              style: AppTheme.mono(
                color: AppTheme.accentSoft,
                fontWeight: FontWeight.w700,
                fontSize: 20,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "UPSOLVE NEXT",
                  style: TextStyle(
                    color: AppTheme.accentSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rec.name,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  "$detail${rec.rating != null ? ' · ${rec.rating}' : ''}",
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 13.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 16, color: AppTheme.accentSoft),
        ],
      ),
    );
  }

  Widget _buildPacingTimelineCard(ContestDebrief d) {
    final maxMin = d.durationMinutes.toDouble();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: "Pacing",
            trailing: d.longestDrySpellMinutes != null
                ? Text(
                    "Max gap ${d.longestDrySpellMinutes}m",
                    style: AppTheme.mono(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 16),
          if (d.timeline.isEmpty)
            const Text(
              "No live CONTESTANT submissions recorded for this round.",
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
            )
          else ...[
            SizedBox(
              height: 62,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: 30,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: AppTheme.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      ...d.timeline.map((ev) {
                        final ratio =
                            (ev.minutes / maxMin).clamp(0.0, 1.0);
                        final left = (ratio * (width - 24)).clamp(0.0, width - 24);
                        final color =
                            ev.isAc ? AppTheme.success : AppTheme.danger;
                        return Positioned(
                          left: left,
                          top: ev.isAc ? 2 : 24,
                          child: Tooltip(
                            message:
                                "${ev.problemIndex}: ${AppTheme.shortVerdict(ev.verdict)} at ${ev.minutes}m",
                            child: Column(
                              children: [
                                if (ev.isAc)
                                  Text(
                                    ev.problemIndex,
                                    style: AppTheme.mono(
                                      color: AppTheme.success,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                Container(
                                  width: ev.isAc ? 16 : 12,
                                  height: ev.isAc ? 16 : 12,
                                  margin: EdgeInsets.only(top: ev.isAc ? 4 : 3),
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: AppTheme.bg, width: 2),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("0m",
                    style: AppTheme.mono(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
                Text("${(d.durationMinutes / 2).round()}m",
                    style: AppTheme.mono(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
                Text("${d.durationMinutes}m",
                    style: AppTheme.mono(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500)),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Icon(Icons.circle, size: 10, color: AppTheme.success),
                SizedBox(width: 6),
                Text("Accepted",
                    style: TextStyle(
                        color: AppTheme.textSecondary, fontSize: 13)),
                SizedBox(width: 16),
                Icon(Icons.circle, size: 10, color: AppTheme.danger),
                SizedBox(width: 6),
                Text("Wrong / TLE / RE",
                    style: TextStyle(
                        color: AppTheme.textSecondary, fontSize: 13)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProblemRoster(ContestDebrief d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: "Problems",
          trailing: Text(
            "${d.liveSolvedCount}/${d.problems.length}",
            style: AppTheme.mono(
              color: AppTheme.textSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (d.problems.isEmpty)
          const AppCard(
            child: Text(
              "Problem roster could not be loaded for this contest.",
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          )
        else
          ...d.problems.map((p) {
            Color statusColor;
            String statusLabel;
            if (p.solvedLive) {
              statusColor = AppTheme.success;
              final pen = p.wrongBeforeAc > 0 ? " (-${p.wrongBeforeAc})" : "";
              statusLabel = "AC · ${p.solveMinutes}m$pen";
            } else if (p.upsolved) {
              statusColor = AppTheme.cyan;
              statusLabel = "Upsolved";
            } else if (p.liveAttempts > 0) {
              statusColor = AppTheme.danger;
              final testStr =
                  p.failedOnTest != null ? " #${p.failedOnTest}" : "";
              statusLabel =
                  "${AppTheme.shortVerdict(p.lastLiveVerdict)}$testStr · ${p.liveAttempts}x";
            } else {
              statusColor = AppTheme.textMuted;
              statusLabel = "Not attempted";
            }

            return AppCard(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              onTap: () => _openProblem(p),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(13),
                      border:
                          Border.all(color: statusColor.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      p.index,
                      style: AppTheme.mono(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.name,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (p.rating != null) ...[
                              const SizedBox(width: 8),
                              RatingBadge(rating: p.rating, fontSize: 12.5),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (p.tags.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            p.tags.take(3).map((t) => '#$t').join('  '),
                            style: const TextStyle(
                                color: AppTheme.textMuted, fontSize: 12.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: AppTheme.textMuted),
                ],
              ),
            );
          }),
      ],
    );
  }

  Color _donutSliceColor(int i) {
    const palette = [
      AppTheme.danger,
      AppTheme.accent,
      AppTheme.accentSoft,
      Color(0xFF5B6387),
      Color(0xFF3E4566),
    ];
    return palette[i % palette.length];
  }

  Widget _buildVerdictDonutCard(ContestDebrief d) {
    final mistakes = d.liveWrongVerdicts;
    final entries = mistakes.entries.toList();
    final totalWrong = mistakes.values.fold<int>(0, (sum, v) => sum + v);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: "Errors"),
          const SizedBox(height: 16),
          if (mistakes.isEmpty)
            const Row(
              children: [
                Icon(Icons.verified_rounded, color: AppTheme.success, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    "Zero wrong submissions",
                    style: TextStyle(
                      color: AppTheme.success,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                SizedBox(
                  width: 156,
                  height: 156,
                  child: PieChart(
                    PieChartData(
                      centerSpaceRadius: 36,
                      sectionsSpace: 3,
                      sections: List.generate(entries.length, (i) {
                        final e = entries[i];
                        return PieChartSectionData(
                          value: e.value.toDouble(),
                          title: AppTheme.shortVerdict(e.key),
                          color: _donutSliceColor(i),
                          radius: 40,
                          titleStyle: AppTheme.mono(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: List.generate(entries.length, (i) {
                      final e = entries[i];
                      final color = _donutSliceColor(i);
                      final pct = totalWrong == 0
                          ? 0
                          : ((e.value / totalWrong) * 100).round();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(3.5),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppTheme.shortVerdict(e.key),
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            Text(
                              "${e.value}x ($pct%)",
                              style: AppTheme.mono(
                                color: AppTheme.textSecondary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildDeterministicTakeaways(ContestDebrief d) {
    final chips = <(IconData, String)>[];

    if (d.totalWrongOnSolved > 0) {
      chips.add((
        Icons.warning_amber_rounded,
        "${d.totalWrongOnSolved} penalty WA${d.totalWrongOnSolved == 1 ? '' : 's'}",
      ));
    } else if (d.liveSolvedCount > 0) {
      chips.add((Icons.verified_rounded, "0 penalty WAs"));
    }

    if (d.longestDrySpellMinutes != null && d.longestDrySpellMinutes! >= 40) {
      chips.add((
        Icons.hourglass_bottom_rounded,
        "${d.longestDrySpellMinutes}m dry spell",
      ));
    }

    final liveRatings = d.problems
        .where((p) => p.solvedLive && p.rating != null)
        .map((p) => p.rating!)
        .toList();
    if (liveRatings.isNotEmpty) {
      liveRatings.sort();
      chips.add((
        Icons.bolt_rounded,
        "Peak solve ${liveRatings.last}",
      ));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: chips
          .map(
            (c) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(c.$1, size: 17, color: AppTheme.accentSoft),
                  const SizedBox(width: 8),
                  Text(
                    c.$2,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildAiDebriefCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded,
                  size: 18, color: AppTheme.accentSoft),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "AI Strategy",
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (streamingAi && aiStrategy.isNotEmpty)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 1.8, color: AppTheme.accentSoft),
                )
              else if (!streamingAi && debrief != null)
                IconButton(
                  tooltip: "Regenerate strategy",
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.refresh_rounded,
                      size: 19, color: AppTheme.textSecondary),
                  onPressed: () => _startAiStrategyStream(debrief!),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (loadingAi && aiStrategy.isEmpty)
            const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppTheme.accent),
                ),
                SizedBox(width: 12),
                Text(
                  "Analyzing your contest log...",
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 14.5),
                ),
              ],
            )
          else
            MarkdownBody(
              data: streamingAi ? "$aiStrategy ▍" : aiStrategy,
              selectable: !streamingAi,
              styleSheet: MarkdownStyleSheet(
                p: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 15, height: 1.6),
                strong: const TextStyle(
                    color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                listBullet: const TextStyle(
                    color: AppTheme.accentSoft, fontSize: 15),
              ),
            ),
        ],
      ),
    );
  }
}
