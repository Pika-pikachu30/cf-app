import 'package:flutter/material.dart';
import 'problem_details_page.dart';
import 'services/cf_repository.dart';
import 'theme/app_theme.dart';

enum _SolvedSort { newest, hardest, easiest }

class SolvedProblemsPage extends StatefulWidget {
  final String handle;
  final bool embedded;

  const SolvedProblemsPage({
    super.key,
    required this.handle,
    this.embedded = false,
  });

  @override
  State<SolvedProblemsPage> createState() => _SolvedProblemsPageState();
}

class _SolvedProblemsPageState extends State<SolvedProblemsPage> {
  bool loading = true;
  List<SolvedProblemItem> solved = [];
  List<int> availableRatings = [];
  List<String> availableTags = [];

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  int? _selectedRating;
  String? _selectedTag;
  _SolvedSort _sort = _SolvedSort.newest;

  @override
  void initState() {
    super.initState();
    CfRepository.version.addListener(_onRepoUpdate);
    _loadSolved();
  }

  @override
  void dispose() {
    CfRepository.version.removeListener(_onRepoUpdate);
    _searchController.dispose();
    super.dispose();
  }

  void _onRepoUpdate() {
    final cached = CfRepository.getCached(widget.handle);
    if (cached != null && mounted) {
      _applyProfile(cached);
    }
  }

  void _applyProfile(CfProfileData data) {
    final ratings = <int>{};
    final tags = <String>{};
    for (final p in data.solvedProblems) {
      if (p.rating != null) ratings.add(p.rating!);
      tags.addAll(p.tags);
    }
    setState(() {
      solved = data.solvedProblems;
      availableRatings = ratings.toList()..sort();
      availableTags = tags.toList()..sort();
      if (_selectedRating != null && !ratings.contains(_selectedRating)) {
        _selectedRating = null;
      }
      if (_selectedTag != null && !tags.contains(_selectedTag)) {
        _selectedTag = null;
      }
      loading = false;
    });
  }

  Future<void> _loadSolved({bool forceRefresh = false}) async {
    try {
      final data =
          await CfRepository.load(widget.handle, forceRefresh: forceRefresh);
      if (!mounted) return;
      _applyProfile(data);
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  List<SolvedProblemItem> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = solved.where((p) {
      if (_selectedRating != null && p.rating != _selectedRating) return false;
      if (_selectedTag != null && !p.tags.contains(_selectedTag)) return false;
      if (q.isNotEmpty) {
        final inName = p.name.toLowerCase().contains(q);
        final inId = "${p.contestId ?? ''}${p.index}".toLowerCase().contains(q);
        final inTag = p.tags.any((t) => t.toLowerCase().contains(q));
        if (!inName && !inId && !inTag) return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case _SolvedSort.newest:
        list.sort((a, b) => b.solvedAt.compareTo(a.solvedAt));
      case _SolvedSort.hardest:
        list.sort((a, b) => (b.rating ?? -1).compareTo(a.rating ?? -1));
      case _SolvedSort.easiest:
        list.sort((a, b) => (a.rating ?? 9999).compareTo(b.rating ?? 9999));
    }
    return list;
  }

  bool get _hasFilters =>
      _query.trim().isNotEmpty ||
      _selectedRating != null ||
      _selectedTag != null;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedRating = null;
      _selectedTag = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;

    final body = loading
        ? const Center(child: CircularProgressIndicator(color: AppTheme.accent))
        : RefreshIndicator(
            color: AppTheme.accent,
            backgroundColor: AppTheme.surface,
            onRefresh: () => _loadSolved(forceRefresh: true),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _query = val),
                        style: const TextStyle(
                            color: AppTheme.textPrimary, fontSize: 15.5),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded,
                              color: AppTheme.textSecondary, size: 22),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 20, color: AppTheme.textSecondary),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          hintText: "Search problems...",
                          hintStyle: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 14.5),
                          filled: true,
                          fillColor: AppTheme.surface,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 15),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: AppTheme.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: AppTheme.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: AppTheme.accent),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Dynamic Filters Row (All Ratings + All Tags + Sort + Clear)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _dropdownChip<int?>(
                              value: _selectedRating,
                              hint: "All Ratings",
                              items: [
                                const DropdownMenuItem<int?>(
                                    value: null, child: Text("All Ratings")),
                                ...availableRatings.map(
                                  (r) => DropdownMenuItem<int?>(
                                    value: r,
                                    child: Text(
                                      "$r",
                                      style: TextStyle(
                                        color: AppTheme.ratingColor(r),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedRating = v),
                            ),
                            const SizedBox(width: 8),
                            _dropdownChip<String?>(
                              value: _selectedTag,
                              hint: "All Tags",
                              items: [
                                const DropdownMenuItem<String?>(
                                    value: null, child: Text("All Tags")),
                                ...availableTags.map(
                                  (t) => DropdownMenuItem<String?>(
                                    value: t,
                                    child: Text(t),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedTag = v),
                            ),
                            const SizedBox(width: 8),
                            _dropdownChip<_SolvedSort>(
                              value: _sort,
                              hint: "Sort",
                              items: const [
                                DropdownMenuItem(
                                    value: _SolvedSort.newest,
                                    child: Text("Newest")),
                                DropdownMenuItem(
                                    value: _SolvedSort.hardest,
                                    child: Text("Hardest")),
                                DropdownMenuItem(
                                    value: _SolvedSort.easiest,
                                    child: Text("Easiest")),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _sort = v);
                              },
                            ),
                            if (_hasFilters) ...[
                              const SizedBox(width: 8),
                              ActionChip(
                                label: const Text("Clear",
                                    style: TextStyle(
                                        color: AppTheme.danger,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700)),
                                backgroundColor:
                                    AppTheme.danger.withValues(alpha: 0.12),
                                side: BorderSide(
                                    color: AppTheme.danger
                                        .withValues(alpha: 0.4)),
                                onPressed: _clearFilters,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "${items.length} / ${solved.length} solved",
                          style: AppTheme.mono(
                              color: AppTheme.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? EmptyStateView(
                          icon: Icons.search_off_rounded,
                          title: solved.isEmpty
                              ? "No Solved Problems Yet"
                              : "No Matching Problems",
                          subtitle: solved.isEmpty
                              ? "Your accepted Codeforces submissions will appear here."
                              : "Try broadening your search or clearing filters.",
                          action: _hasFilters
                              ? ElevatedButton(
                                  onPressed: _clearFilters,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.accent,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text("Clear Filters"),
                                )
                              : null,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _problemCard(items[i]),
                        ),
                ),
              ],
            ),
          );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text("Solved Archive")),
      body: body,
    );
  }

  Widget _dropdownChip<T>({
    required T value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          hint: Text(hint,
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 13.5)),
          dropdownColor: AppTheme.surfaceElevated,
          style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _problemCard(SolvedProblemItem p) {
    final dateStr =
        "${p.solvedAt.year}-${p.solvedAt.month.toString().padLeft(2, '0')}-${p.solvedAt.day.toString().padLeft(2, '0')}";

    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      onTap: p.contestId == null
          ? null
          : () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ProblemDetailsPage(problem: p.toProblemMap()),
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
                  p.contestId != null
                      ? "${p.contestId}${p.index} · ${p.name}"
                      : p.name,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              RatingBadge(rating: p.rating, fontSize: 13),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            dateStr,
            style: AppTheme.mono(
                color: AppTheme.textMuted,
                fontSize: 12.5,
                fontWeight: FontWeight.w500),
          ),
          if (p.tags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: p.tags
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: AppTheme.border.withValues(alpha: 0.75)),
                      ),
                      child: Text(
                        t,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}
