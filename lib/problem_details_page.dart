import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import 'ai_hint_page.dart';
import 'api_service.dart';
import 'theme/app_theme.dart';

class ProblemDetailsPage extends StatefulWidget {
  final Map<String, dynamic> problem;
  const ProblemDetailsPage({super.key, required this.problem});

  @override
  State<ProblemDetailsPage> createState() => _ProblemDetailsPageState();
}

class _ProblemDetailsPageState extends State<ProblemDetailsPage> {
  late Future<String> _summaryFuture;

  @override
  void initState() {
    super.initState();
    _summaryFuture = ApiService.getProblemSummary(
      widget.problem['name'] ?? 'Unknown Problem',
      (widget.problem['contestId'] as num?)?.toInt() ?? 0,
      widget.problem['index']?.toString() ?? '',
    );
  }

  Future<void> _launchProblemStatement() async {
    final contestId = widget.problem['contestId'];
    final index = widget.problem['index'];
    if (contestId == null || index == null || index.toString().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Problem URL unavailable")),
        );
      }
      return;
    }
    final url =
        Uri.parse("https://codeforces.com/contest/$contestId/problem/$index");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not open Codeforces statement")),
        );
      }
    }
  }

  Future<void> _launchEditorial() async {
    final contestId = widget.problem['contestId'];
    final url = Uri.parse(
        "https://www.google.com/search?q=codeforces+contest+$contestId+editorial");
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not launch editorial search")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rating = (widget.problem['rating'] as num?)?.toInt();
    final List<dynamic> tags = widget.problem['tags'] ?? [];

    return Scaffold(
      appBar: AppBar(title: const Text("Problem Analysis")),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.code_rounded,
                              size: 36, color: AppTheme.accentSoft),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.problem['name']?.toString() ?? 'Problem',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            RatingBadge(
                              rating: rating,
                              label: rating != null
                                  ? "Rating $rating"
                                  : "Unrated",
                              fontSize: 13.5,
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: Text(
                                "${widget.problem['contestId']}${widget.problem['index']}",
                                style: AppTheme.mono(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const SectionHeader(title: "Overview"),
                  const SizedBox(height: 10),
                  AppCard(
                    child: FutureBuilder<String>(
                      future: _summaryFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: CircularProgressIndicator(
                                  color: AppTheme.accent),
                            ),
                          );
                        }
                        return MarkdownBody(
                          data: snapshot.data ?? "Summary unavailable.",
                          styleSheet: MarkdownStyleSheet(
                            p: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 15.5,
                              height: 1.6,
                            ),
                            strong: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            listBullet: const TextStyle(
                                color: AppTheme.accentSoft, fontSize: 15.5),
                          ),
                        );
                      },
                    ),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const SectionHeader(title: "Tags"),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: tags
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: Text(
                                tag.toString(),
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(top: BorderSide(color: AppTheme.border)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _launchProblemStatement,
                          icon: const Icon(Icons.launch_rounded, size: 16),
                          label: const Text("Read Statement on Codeforces",
                              overflow: TextOverflow.ellipsis),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.textPrimary,
                            side: const BorderSide(color: AppTheme.border),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _launchEditorial,
                        icon: const Icon(Icons.article_outlined, size: 16),
                        label: const Text("Find Editorial"),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.textSecondary,
                          side: const BorderSide(color: AppTheme.border),
                          padding: const EdgeInsets.symmetric(
                              vertical: 13, horizontal: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PrimaryButton(
                    height: 54,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AiHintPage(problem: widget.problem),
                        ),
                      );
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome_rounded,
                            color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text(
                          "Ask AI for Hints",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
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
}
