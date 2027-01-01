import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'problem_details_page.dart';
import 'services/cf_repository.dart';
import 'theme/app_theme.dart';

class RecommendationsPage extends StatefulWidget {
  final String handle;
  final bool embedded;

  const RecommendationsPage({
    super.key,
    required this.handle,
    this.embedded = false,
  });

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  bool loading = true;
  bool usingAi = false;
  bool isSearching = false;
  List<Map<String, dynamic>> finalProblems = [];
  List<UpsolveTarget> upsolveQueue = [];
  List<String> weakTags = [];

  final TextEditingController _contestController = TextEditingController();
  final TextEditingController _indexController =
      TextEditingController(text: 'A');

  @override
  void initState() {
    super.initState();
    CfRepository.version.addListener(_onRepoUpdate);
    _engineStart();
  }

  @override
  void dispose() {
    CfRepository.version.removeListener(_onRepoUpdate);
    _contestController.dispose();
    _indexController.dispose();
    super.dispose();
  }

  void _onRepoUpdate() {
    if (mounted) _engineStart();
  }

  Future<void> _engineStart({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        loading = true;
        usingAi = false;
      });
    }

    try {
      final results = await Future.wait([
        CfRepository.load(widget.handle, forceRefresh: forceRefresh),
        ApiService.fetchProblemSet(),
      ]);

      final profile = results[0] as CfProfileData;
      final problemData = results[1] as Map<String, dynamic>;

      final derivedWeakTags = profile.weakestTopics.map((t) => t.tag).toList();
      final activeWeakTags = derivedWeakTags.isNotEmpty
          ? derivedWeakTags
          : ["greedy", "implementation", "math"];

      final currentRating = profile.rating ?? 1000;
      // Target sweet spot: [rating, rating + 200] (or [800, 1200] for unrated/low)
      final minTarget = math.max(800, (currentRating ~/ 100) * 100);
      final maxTarget = minTarget + 200;

      final List allProblems =
          (problemData['result']?['problems'] as List?) ?? [];

      // Prioritize unsolved problems matching weak tags first, then shuffle for freshness
      final weakMatches = <Map<String, dynamic>>[];
      final ratingMatches = <Map<String, dynamic>>[];
      final weakSet = activeWeakTags.toSet();

      for (final raw in allProblems) {
        final p = Map<String, dynamic>.from(raw as Map);
        final pRating = (p['rating'] as num?)?.toInt();
        if (pRating == null || pRating < minTarget || pRating > maxTarget) {
          continue;
        }
        final key = "${p['contestId']}-${p['index']}";
        if (profile.solvedIds.contains(key)) continue;

        final tags = (p['tags'] as List? ?? []).map((e) => e.toString());
        if (tags.any(weakSet.contains)) {
          weakMatches.add(p);
        } else {
          ratingMatches.add(p);
        }
      }

      final rand = math.Random();
      weakMatches.shuffle(rand);
      ratingMatches.shuffle(rand);

      final candidates = <Map<String, dynamic>>[
        ...weakMatches.take(20),
        ...ratingMatches.take(10),
      ];

      if (mounted) {
        setState(() {
          weakTags = activeWeakTags;
          upsolveQueue = profile.upsolveTargets.take(5).toList();
          usingAi = true;
        });
      }

      final aiSelection = candidates.isNotEmpty
          ? await ApiService.getAiRecommendations(
              candidates, activeWeakTags, currentRating)
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        if (aiSelection.isNotEmpty) {
          finalProblems = List<Map<String, dynamic>>.from(aiSelection);
        } else {
          finalProblems = candidates.take(6).map((p) {
            final matched = (p['tags'] as List? ?? [])
                .map((e) => e.toString())
                .where(weakSet.contains)
                .toList();
            final reason = matched.isNotEmpty
                ? "Targets your focus topic (${matched.join(', ')}) at rating ${p['rating']}."
                : "Stretch problem near your current rating ($minTarget–$maxTarget).";
            return Map<String, dynamic>.from(p)..['aiReason'] = reason;
          }).toList();
        }
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  Future<void> _handleManualSearch() async {
    final cidText = _contestController.text.trim();
    final idxText = _indexController.text.trim().toUpperCase();
    if (cidText.isEmpty || idxText.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Enter both Contest ID and Problem Index (e.g. 1900 C1)"),
            backgroundColor: AppTheme.danger,
          ),
        );
      return;
    }

    final cid = int.tryParse(cidText);
    if (cid == null || cid <= 0) return;

    setState(() => isSearching = true);
    final metadata = await ApiService.fetchProblemMetadata(cid, idxText);
    if (!mounted) return;
    setState(() => isSearching = false);

    if (metadata != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProblemDetailsPage(problem: metadata),
        ),
      );
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text("Problem $cid$idxText not found on Codeforces."),
            backgroundColor: AppTheme.danger,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = loading
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppTheme.accent),
                const SizedBox(height: 16),
                Text(
                  usingAi
                      ? "Curating problems for your weak topics..."
                      : "Analyzing profile & loading problemset...",
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 15),
                ),
              ],
            ),
          )
        : RefreshIndicator(
            color: AppTheme.accent,
            backgroundColor: AppTheme.surface,
            onRefresh: () => _engineStart(forceRefresh: true),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
              children: [
                _buildManualSearch(),
                const SizedBox(height: 20),

                // Dedicated Upsolving Queue
                if (upsolveQueue.isNotEmpty) ...[
                  const SectionHeader(title: "Upsolve Queue"),
                  const SizedBox(height: 12),
                  ...upsolveQueue.map(_buildUpsolveCard),
                  const SizedBox(height: 24),
                ],

                if (weakTags.isNotEmpty) _buildWeaknessHeader(),
                SectionHeader(
                  title: "For You",
                  trailing: TextButton.icon(
                    onPressed: () => _engineStart(),
                    icon: const Icon(Icons.shuffle_rounded,
                        size: 18, color: AppTheme.accentSoft),
                    label: const Text("Shuffle",
                        style: TextStyle(
                            color: AppTheme.accentSoft,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 10),
                if (finalProblems.isEmpty)
                  const AppCard(
                    child: EmptyStateView(
                      icon: Icons.explore_off_rounded,
                      title: "No Recommendations Ready",
                      subtitle: "Pull down to refresh the Codeforces problemset.",
                    ),
                  )
                else
                  ...finalProblems.map(_buildAiProblemCard),
              ],
            ),
          );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text("Practice")),
      body: body,
    );
  }

  Widget _buildManualSearch() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Find Problem",
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _contestController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: "Contest ID",
                    hintText: "e.g. 1900",
                    labelStyle: const TextStyle(color: AppTheme.textSecondary),
                    hintStyle: const TextStyle(color: AppTheme.textMuted),
                    filled: true,
                    fillColor: AppTheme.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _indexController,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  decoration: InputDecoration(
                    labelText: "Index",
                    hintText: "C1",
                    labelStyle: const TextStyle(color: AppTheme.textSecondary),
                    hintStyle: const TextStyle(color: AppTheme.textMuted),
                    filled: true,
                    fillColor: AppTheme.bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: isSearching ? null : _handleManualSearch,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: isSearching
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpsolveCard(UpsolveTarget u) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      borderColor: AppTheme.warning.withValues(alpha: 0.35),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProblemDetailsPage(problem: u.toProblemMap()),
          ),
        );
      },
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              u.index,
              style: AppTheme.mono(
                color: AppTheme.warning,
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
                Text(
                  "${u.contestId}${u.index} · ${u.name}",
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  "${AppTheme.shortVerdict(u.lastVerdict)} · ${u.failedAttempts}x",
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
          if (u.rating != null) ...[
            const SizedBox(width: 8),
            RatingBadge(rating: u.rating, fontSize: 13),
          ],
        ],
      ),
    );
  }

  Widget _buildWeaknessHeader() {
    return Container(
      padding: const EdgeInsets.all(13),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.track_changes_rounded,
              color: AppTheme.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Focus Tags",
                  style: TextStyle(
                    color: AppTheme.warning,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  weakTags.join(" · ").toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiProblemCard(Map<String, dynamic> p) {
    final List tags = p['tags'] as List? ?? [];
    final rating = (p['rating'] as num?)?.toInt();

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProblemDetailsPage(problem: p)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  "${p['contestId']}${p['index']} · ${p['name']}",
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              RatingBadge(rating: rating, fontSize: 13),
            ],
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: tags
                  .take(4)
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: AppTheme.border.withValues(alpha: 0.75)),
                      ),
                      child: Text(
                        "#$tag",
                        style: const TextStyle(
                          color: AppTheme.accentSoft,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (p['aiReason'] != null &&
              p['aiReason'].toString().trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              p['aiReason'].toString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
