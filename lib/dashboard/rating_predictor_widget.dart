import 'package:flutter/material.dart';
import '../api_service.dart';
import '../theme/app_theme.dart';

class RatingPredictorWidget extends StatefulWidget {
  final String handle;
  final int? initialRating;

  const RatingPredictorWidget({
    super.key,
    required this.handle,
    this.initialRating,
  });

  @override
  State<RatingPredictorWidget> createState() => _RatingPredictorWidgetState();
}

class _RatingPredictorWidgetState extends State<RatingPredictorWidget> {
  final TextEditingController _userRatingController = TextEditingController();
  final TextEditingController _rankController = TextEditingController();
  final TextEditingController _contestIdController = TextEditingController();

  String _selectedDivision = "Div. 2";
  final List<String> _divisions = const [
    "Div. 1",
    "Div. 2",
    "Div. 3",
    "Div. 4",
    "Edu",
  ];

  bool _useContestStandings = false;
  bool _predicting = false;
  bool _predictorExpanded = true;

  Map<String, dynamic>? _result;
  String? _predictionError;

  @override
  void initState() {
    super.initState();
    if (widget.initialRating != null) {
      _userRatingController.text = widget.initialRating.toString();
    } else {
      _loadUserRating();
    }
  }

  @override
  void didUpdateWidget(covariant RatingPredictorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRating != null &&
        _userRatingController.text.isEmpty) {
      _userRatingController.text = widget.initialRating.toString();
    }
  }

  @override
  void dispose() {
    _userRatingController.dispose();
    _rankController.dispose();
    _contestIdController.dispose();
    super.dispose();
  }

  Future<void> _loadUserRating() async {
    final userRating = await ApiService.getUserRating(widget.handle);
    if (userRating != null && mounted && _userRatingController.text.isEmpty) {
      _userRatingController.text = userRating.toString();
      setState(() {});
    }
  }

  Future<void> _predict() async {
    final rating = int.tryParse(_userRatingController.text.trim()) ?? 0;
    final rank = int.tryParse(_rankController.text.trim());
    final contestId = int.tryParse(_contestIdController.text.trim());

    if (_useContestStandings) {
      if (contestId == null || contestId <= 0) {
        setState(() {
          _predictionError = "Enter a valid Contest ID for Contest Mode";
          _result = null;
        });
        return;
      }
      if (rank != null && rank <= 0) {
        setState(() {
          _predictionError = "Rank must be a positive number";
          _result = null;
        });
        return;
      }
    } else {
      if (rating < 0 || rank == null || rank <= 0) {
        setState(() {
          _predictionError = "Enter valid rating and rank";
          _result = null;
        });
        return;
      }
    }

    setState(() {
      _predicting = true;
      _predictionError = null;
      _result = null;
    });

    try {
      Map<String, dynamic> res;
      if (_useContestStandings) {
        res = await ApiService.predictRatingChangeFromContest(
          contestId: contestId!,
          currentRating: rating,
          rank: rank,
          handle: rank == null ? widget.handle : null,
        );
      } else {
        res = await ApiService.predictRatingChange(
          currentRating: rating,
          rank: rank!,
          division: _selectedDivision,
        );
      }

      if (!mounted) return;
      if (res['error'] != null) {
        setState(() {
          _predictionError = res['error'].toString();
          _result = null;
          _predicting = false;
        });
      } else {
        setState(() {
          _result = res;
          _predictionError = null;
          _predicting = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _predictionError = "Prediction failed: $e";
        _predicting = false;
      });
    }
  }

  Widget _buildInputField(
    TextEditingController ctrl,
    String label, {
    String? hint,
    bool enabled = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          enabled: enabled,
          keyboardType: TextInputType.number,
          style: AppTheme.mono(color: AppTheme.textPrimary, fontSize: 15.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 13.5),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            filled: true,
            fillColor: enabled
                ? AppTheme.bg
                : AppTheme.bg.withValues(alpha: 0.45),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppTheme.accent),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            InkWell(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
              onTap: () =>
                  setState(() => _predictorExpanded = !_predictorExpanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppTheme.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.auto_graph_rounded,
                          color: AppTheme.accentSoft, size: 18),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        "Rating Predictor",
                        style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (_predictorExpanded)
                      GestureDetector(
                        onTap: () => setState(() {
                          _useContestStandings = !_useContestStandings;
                          _predictionError = null;
                          _result = null;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _useContestStandings
                                ? AppTheme.cyan.withValues(alpha: 0.16)
                                : AppTheme.accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _useContestStandings
                                  ? AppTheme.cyan.withValues(alpha: 0.6)
                                  : AppTheme.accent.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            _useContestStandings ? "Contest Mode" : "Quick Mode",
                            style: TextStyle(
                              color: _useContestStandings
                                  ? AppTheme.cyan
                                  : AppTheme.accentSoft,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Icon(
                      _predictorExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppTheme.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            if (_predictorExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  children: [
                    Divider(
                      color: AppTheme.border.withValues(alpha: 0.6),
                      height: 1,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Division",
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                height: 50,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: _useContestStandings
                                      ? AppTheme.bg.withValues(alpha: 0.45)
                                      : AppTheme.bg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedDivision,
                                    dropdownColor: AppTheme.surfaceElevated,
                                    isExpanded: true,
                                    style: TextStyle(
                                      color: _useContestStandings
                                          ? AppTheme.textMuted
                                          : AppTheme.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    items: _divisions
                                        .map((d) => DropdownMenuItem(
                                            value: d, child: Text(d)))
                                        .toList(),
                                    onChanged: _useContestStandings
                                        ? null
                                        : (val) {
                                            if (val != null) {
                                              setState(() =>
                                                  _selectedDivision = val);
                                            }
                                          },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInputField(
                            _contestIdController,
                            "Contest ID",
                            hint: "e.g. 2000",
                            enabled: _useContestStandings,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInputField(
                            _userRatingController,
                            "Current Rating",
                            hint: "0 if unrated",
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInputField(
                            _rankController,
                            _useContestStandings
                                ? "Rank (blank = auto)"
                                : "Expected Rank",
                            hint: _useContestStandings ? "Auto by handle" : "500",
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    PrimaryButton(
                      height: 52,
                      onTap: _predicting ? null : _predict,
                      child: _predicting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              "Predict Delta",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                              ),
                            ),
                    ),
                    if (_predictionError != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppTheme.danger.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          _predictionError!,
                          style: const TextStyle(
                              color: AppTheme.danger,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (_result != null) ...[
                      const SizedBox(height: 14),
                      _buildResultCard(_result!),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(Map<String, dynamic> res) {
    final delta = (res['delta'] as num?)?.toInt() ?? 0;
    final perf = (res['performance'] as num?)?.toInt() ?? 0;
    final newRating = (res['newRating'] as num?)?.toInt() ?? 0;
    final margin = (res['margin'] as num?)?.toInt() ?? 0;
    final exact = res['exact'] == true;
    final isRankOnePerf = res['isRankOnePerf'] == true;
    final samplesUsed = (res['samplesUsed'] as num?)?.toInt();
    final resolvedRank = (res['resolvedRank'] as num?)?.toInt();
    final contestName = res['contestName'] as String?;

    final isPositive = delta >= 0;
    final deltaColor = isPositive ? AppTheme.success : AppTheme.danger;
    final deltaText = exact || margin == 0
        ? "${isPositive ? '+' : ''}$delta"
        : "${isPositive ? '+' : ''}$delta ± $margin";

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exact ? "EXACT DELTA" : "DELTA",
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          isPositive
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: deltaColor,
                          size: 24,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          deltaText,
                          style: AppTheme.mono(
                            color: deltaColor,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    "NEW RATING",
                    style: TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  RatingBadge(
                    rating: newRating,
                    label: "$newRating · ${AppTheme.shortRank(newRating)}",
                    fontSize: 13.5,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(color: AppTheme.border.withValues(alpha: 0.5), height: 1),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded,
                      size: 18, color: AppTheme.cyan),
                  const SizedBox(width: 5),
                  const Text(
                    "Performance: ",
                    style:
                        TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                  ),
                  Text(
                    isRankOnePerf
                        ? "$perf+ (Rank #1)"
                        : "$perf (${AppTheme.shortRank(perf)})",
                    style: AppTheme.mono(
                      color: AppTheme.ratingColor(perf),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (resolvedRank != null)
                Text(
                  "Rank #$resolvedRank",
                  style: AppTheme.mono(
                      color: AppTheme.textSecondary, fontSize: 13),
                ),
            ],
          ),
          if (contestName != null || samplesUsed != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                exact
                    ? (contestName ?? 'Official standings')
                    : "$_selectedDivision · $samplesUsed rounds",
                style: const TextStyle(
                    color: AppTheme.textMuted, fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
