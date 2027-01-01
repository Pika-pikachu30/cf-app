import 'package:flutter/material.dart';
import '../problem_details_page.dart';
import '../theme/app_theme.dart';

class ActivityList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const ActivityList({super.key, required this.items});

  String _relativeTime(int? sec) {
    if (sec == null || sec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(sec * 1000);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: "Recent Activity"),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const AppCard(
            child: EmptyStateView(
              icon: Icons.history_rounded,
              title: "No Recent Submissions",
              subtitle: "Your latest Codeforces submissions will show up here.",
            ),
          )
        else
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: List.generate(items.length, (i) {
                final item = items[i];
                final verdict = item['verdict']?.toString();
                final vColor = AppTheme.verdictColor(verdict);
                final rating = (item['rating'] as num?)?.toInt();
                final contestId = (item['contestId'] as num?)?.toInt();
                final index = (item['index'] ?? '').toString();
                final name = (item['name'] ?? 'Unknown Problem').toString();
                final timeAgo = _relativeTime(
                    (item['creationTimeSeconds'] as num?)?.toInt());

                return Column(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.vertical(
                        top: i == 0 ? const Radius.circular(16) : Radius.zero,
                        bottom: i == items.length - 1
                            ? const Radius.circular(16)
                            : Radius.zero,
                      ),
                      onTap: contestId == null
                          ? null
                          : () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ProblemDetailsPage(
                                    problem: {
                                      'contestId': contestId,
                                      'index': index,
                                      'name': name,
                                      'rating': rating,
                                      'tags': item['tags'] ?? const [],
                                    },
                                  ),
                                ),
                              );
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 52,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: vColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                    color: vColor.withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                AppTheme.shortVerdict(verdict),
                                style: AppTheme.mono(
                                  color: vColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    contestId != null
                                        ? "$contestId$index · $name"
                                        : name,
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      if (rating != null) ...[
                                        Text(
                                          "$rating",
                                          style: AppTheme.mono(
                                            color: AppTheme.ratingColor(rating),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const Text(
                                          " · ",
                                          style: TextStyle(
                                              color: AppTheme.textMuted,
                                              fontSize: 13),
                                        ),
                                      ],
                                      Text(
                                        timeAgo,
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                size: 20, color: AppTheme.textMuted),
                          ],
                        ),
                      ),
                    ),
                    if (i < items.length - 1)
                      Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: AppTheme.border.withValues(alpha: 0.5),
                      ),
                  ],
                );
              }),
            ),
          ),
      ],
    );
  }
}
