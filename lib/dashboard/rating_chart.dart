import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class RatingChart extends StatelessWidget {
  final Map<int, int> data;
  const RatingChart({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final keys = data.keys.toList()..sort();

    if (keys.isEmpty) {
      return const AppCard(
        child: EmptyStateView(
          icon: Icons.bar_chart_rounded,
          title: "No Rated Problems Solved Yet",
          subtitle:
              "Once you solve rated problems on Codeforces, your unique difficulty breakdown will appear here.",
        ),
      );
    }

    final maxSolved = data.values.reduce(math.max);
    final yMax = math.max(4, (maxSolved * 1.2).ceil()).toDouble();
    final totalRatedUnique = data.values.fold<int>(0, (sum, v) => sum + v);

    // Ensure every bar has comfortable width; scroll horizontally when many buckets exist
    final double chartWidth = math.max(340, keys.length * 48.0);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: "Difficulty",
            trailing: Text(
              "$totalRatedUnique solved",
              style: AppTheme.mono(
                color: AppTheme.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 18),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: chartWidth,
              height: 240,
              child: BarChart(
                BarChartData(
                  maxY: yMax,
                  minY: 0,
                  alignment: BarChartAlignment.spaceAround,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: math.max(1, (yMax / 4).ceilToDouble()),
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: AppTheme.border.withValues(alpha: 0.5),
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      tooltipBgColor: AppTheme.surfaceElevated,
                      tooltipRoundedRadius: 10,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final rating = keys[group.x.toInt()];
                        final count = rod.toY.round();
                        return BarTooltipItem(
                          "Rating $rating\n",
                          AppTheme.mono(
                            color: AppTheme.accentSoft,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                          children: [
                            TextSpan(
                              text: "$count solved",
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        );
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
                        reservedSize: 36,
                        interval: math.max(1, (yMax / 4).ceilToDouble()),
                        getTitlesWidget: (value, meta) {
                          if (value == meta.max) return const SizedBox.shrink();
                          return Text(
                            "${value.toInt()}",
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
                        reservedSize: 32,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= keys.length) {
                            return const SizedBox.shrink();
                          }
                          final r = keys[idx];
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              "$r",
                              style: AppTheme.mono(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(keys.length, (i) {
                    final rating = keys[i];
                    final count = data[rating]!.toDouble();
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: count,
                          width: 22,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(7)),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              AppTheme.accent.withValues(alpha: 0.45),
                              AppTheme.accentSoft,
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
