import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../api_service.dart';

class TopicMastery {
  final String tag;
  final int uniqueSolved;
  final int uniqueAttempted;
  final int acSubmissions;
  final int totalSubmissions;
  final int avgDifficulty;
  final int maxDifficulty;
  final double solveRate; // Bayesian-smoothed 0..1
  final double rawSolveRatio; // uniqueSolved / uniqueAttempted (0..1)
  final double submissionAccuracy; // acSubmissions / totalSubmissions (0..1)
  final double masteryScore; // Honest 0..100 score combining Volume + Reliability + Difficulty
  final String masteryLevel; // Unproven, Beginner, Developing, Proficient, Strong, Master

  const TopicMastery({
    required this.tag,
    required this.uniqueSolved,
    required this.uniqueAttempted,
    required this.acSubmissions,
    required this.totalSubmissions,
    required this.avgDifficulty,
    required this.maxDifficulty,
    required this.solveRate,
    required this.rawSolveRatio,
    required this.submissionAccuracy,
    required this.masteryScore,
    required this.masteryLevel,
  });

  int get unsolvedCount => math.max(0, uniqueAttempted - uniqueSolved);
}

class DailyActivity {
  final int totalSubmissions;
  final int uniqueSolved;

  const DailyActivity({
    required this.totalSubmissions,
    required this.uniqueSolved,
  });
}

class SolvedProblemItem {
  final int? contestId;
  final String index;
  final String name;
  final int? rating;
  final List<String> tags;
  final DateTime solvedAt;

  const SolvedProblemItem({
    required this.contestId,
    required this.index,
    required this.name,
    required this.rating,
    required this.tags,
    required this.solvedAt,
  });

  String get id => "${contestId ?? 0}-$index";

  Map<String, dynamic> toProblemMap() => {
        'contestId': contestId,
        'index': index,
        'name': name,
        'rating': rating,
        'tags': tags,
      };
}

class UpsolveTarget {
  final int contestId;
  final String contestName;
  final String index;
  final String name;
  final int? rating;
  final List<String> tags;
  final int failedAttempts;
  final String? lastVerdict;

  const UpsolveTarget({
    required this.contestId,
    required this.contestName,
    required this.index,
    required this.name,
    required this.rating,
    required this.tags,
    required this.failedAttempts,
    required this.lastVerdict,
  });

  Map<String, dynamic> toProblemMap() => {
        'contestId': contestId,
        'index': index,
        'name': name,
        'rating': rating,
        'tags': tags,
      };
}

class ContestSolveRecord {
  final String index;
  final String name;
  final int? rating;
  final List<String> tags;
  final bool solvedLive;
  final bool upsolved;
  final int liveAttempts;
  final int wrongBeforeAc;
  final int? solveMinutes; // Minutes from contest start (live only)
  final String? lastLiveVerdict;
  final int? failedOnTest; // 1-indexed test number where last WA/TLE happened

  const ContestSolveRecord({
    required this.index,
    required this.name,
    required this.rating,
    required this.tags,
    required this.solvedLive,
    required this.upsolved,
    required this.liveAttempts,
    required this.wrongBeforeAc,
    required this.solveMinutes,
    required this.lastLiveVerdict,
    required this.failedOnTest,
  });

  Map<String, dynamic> toProblemMap(int contestId) => {
        'contestId': contestId,
        'index': index,
        'name': name,
        'rating': rating,
        'tags': tags,
      };
}

class ContestTimelineEvent {
  final String problemIndex;
  final int minutes;
  final bool isAc;
  final String verdict;

  const ContestTimelineEvent({
    required this.problemIndex,
    required this.minutes,
    required this.isAc,
    required this.verdict,
  });
}

class ContestDebrief {
  final int contestId;
  final String contestName;
  final int durationMinutes;
  final int? rank;
  final int? oldRating;
  final int? newRating;
  final int? delta;
  final List<ContestSolveRecord> problems;
  final List<ContestTimelineEvent> timeline;
  final Map<String, int> liveWrongVerdicts;
  final int liveSolvedCount;
  final int upsolvedCount;
  final int totalLiveSubmissions;
  final int totalWrongOnSolved;
  final int? firstSolveMinutes;
  final int? longestDrySpellMinutes;
  final ContestSolveRecord? recommendedUpsolve;
  final Map<String, dynamic> aiAnalysisPayload;

  const ContestDebrief({
    required this.contestId,
    required this.contestName,
    required this.durationMinutes,
    required this.rank,
    required this.oldRating,
    required this.newRating,
    required this.delta,
    required this.problems,
    required this.timeline,
    required this.liveWrongVerdicts,
    required this.liveSolvedCount,
    required this.upsolvedCount,
    required this.totalLiveSubmissions,
    required this.totalWrongOnSolved,
    required this.firstSolveMinutes,
    required this.longestDrySpellMinutes,
    required this.recommendedUpsolve,
    required this.aiAnalysisPayload,
  });
}

class CfProfileData {
  final String handle;
  final Map<String, dynamic>? userInfo;
  final List<dynamic> submissions;
  final List<dynamic> ratingHistory;
  final DateTime loadedAt;

  final int uniqueSolvedCount;
  final Set<String> solvedIds;
  final Map<int, int> ratingDistribution;
  final List<TopicMastery> topicStats;
  final List<TopicMastery> strongestTopics;
  final List<TopicMastery> weakestTopics;
  final List<SolvedProblemItem> solvedProblems;
  final Map<DateTime, DailyActivity> dailyActivity;
  final int currentStreak;
  final int longestStreak;
  final int solvedToday;
  final Map<int, List<Map<String, dynamic>>> liveContestSolves;
  final Map<int, List<String>> contestUpsolves;
  final List<UpsolveTarget> upsolveTargets;

  CfProfileData({
    required this.handle,
    required this.userInfo,
    required this.submissions,
    required this.ratingHistory,
    required this.loadedAt,
    required this.uniqueSolvedCount,
    required this.solvedIds,
    required this.ratingDistribution,
    required this.topicStats,
    required this.strongestTopics,
    required this.weakestTopics,
    required this.solvedProblems,
    required this.dailyActivity,
    required this.currentStreak,
    required this.longestStreak,
    required this.solvedToday,
    required this.liveContestSolves,
    required this.contestUpsolves,
    required this.upsolveTargets,
  });

  int? get rating => (userInfo?['rating'] as num?)?.toInt();
  int? get maxRating => (userInfo?['maxRating'] as num?)?.toInt();
  String? get avatar => userInfo?['titlePhoto'] as String?;

  Map<String, dynamic>? get lastContest => ratingHistory.isNotEmpty
      ? Map<String, dynamic>.from(ratingHistory.last as Map)
      : null;
}

class CfRepository {
  static final Map<String, CfProfileData> _cache = {};
  static final Map<String, Future<CfProfileData>> _inFlight = {};
  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static CfProfileData? getCached(String handle) =>
      _cache[handle.trim().toLowerCase()];

  static void invalidate([String? handle]) {
    if (handle != null) {
      final key = handle.trim().toLowerCase();
      _cache.remove(key);
      _inFlight.remove(key);
    } else {
      _cache.clear();
      _inFlight.clear();
    }
    version.value++;
  }

  static Future<CfProfileData> load(String handle,
      {bool forceRefresh = false}) async {
    final key = handle.trim().toLowerCase();
    if (!forceRefresh && _cache.containsKey(key)) {
      return _cache[key]!;
    }
    if (!forceRefresh && _inFlight.containsKey(key)) {
      return _inFlight[key]!;
    }

    final future = _fetchAndCompute(handle.trim()).then((data) {
      _cache[key] = data;
      _inFlight.remove(key);
      if (forceRefresh) {
        version.value++;
      }
      return data;
    }).catchError((err) {
      _inFlight.remove(key);
      throw err;
    });

    _inFlight[key] = future;
    return future;
  }

  static Future<CfProfileData> _fetchAndCompute(String handle) async {
    final results = await Future.wait([
      ApiService.fetchCodeforcesUser(handle),
      ApiService.fetchSubmissions(handle),
      ApiService.fetchRatingHistory(handle),
    ]);

    final userInfo = results[0] as Map<String, dynamic>?;
    final submissions = results[1] as List<dynamic>;
    final ratingHistory = results[2] as List<dynamic>;

    return buildProfileData(
      handle: handle,
      userInfo: userInfo,
      submissions: submissions,
      ratingHistory: ratingHistory,
    );
  }

  // ===========================================================================
  // PURE, TESTABLE ANALYTICS ENGINE
  // ===========================================================================

  static String problemKey(dynamic problem) {
    final cid = problem['contestId'] ?? problem['problemsetName'] ?? 0;
    final idx = problem['index'] ?? '?';
    return "$cid-$idx";
  }

  static CfProfileData buildProfileData({
    required String handle,
    required Map<String, dynamic>? userInfo,
    required List<dynamic> submissions,
    required List<dynamic> ratingHistory,
  }) {
    final userRating = (userInfo?['rating'] as num?)?.toInt() ?? 1200;

    // 1. Unique solved problems (INCLUDING tagless problems!) & Rating Distribution
    final solvedIds = <String>{};
    final ratingDistribution = <int, int>{};
    final solvedProblemsMap = <String, SolvedProblemItem>{};

    // 2. Daily activity (for heatmap & streaks)
    final daySubCounts = <DateTime, int>{};
    final daySolvedSets = <DateTime, Set<String>>{};

    // 3. Live contest solves vs practice upsolves
    // Map<contestId, Map<index, earliestLiveMinutes>>
    final liveSolvesByContest = <int, Map<String, int>>{};
    final practiceSolvesByContest = <int, Set<String>>{};

    // 4. Attempted-but-unsolved live contest problems for Upsolve Queue
    final contestNames = <int, String>{};
    for (final c in ratingHistory) {
      final cid = (c['contestId'] as num?)?.toInt();
      if (cid != null) {
        contestNames[cid] = (c['contestName'] ?? 'Contest $cid').toString();
      }
    }
    final failedContestProblems = <String, Map<String, dynamic>>{};

    for (final s in submissions) {
      final problem = s['problem'];
      if (problem == null) continue;
      final pId = problemKey(problem);
      final isAc = s['verdict'] == 'OK';
      final pRating = (problem['rating'] as num?)?.toInt();
      final pIndex = (problem['index'] ?? '?').toString();
      final pName = (problem['name'] ?? 'Unknown').toString();
      final pContestId = (problem['contestId'] as num?)?.toInt();
      final tags =
          (problem['tags'] as List? ?? []).map((t) => t.toString()).toList();
      final creationSec = (s['creationTimeSeconds'] as num?)?.toInt() ?? 0;
      final dt = DateTime.fromMillisecondsSinceEpoch(creationSec * 1000);
      final day = DateTime(dt.year, dt.month, dt.day);

      daySubCounts[day] = (daySubCounts[day] ?? 0) + 1;

      if (isAc) {
        daySolvedSets.putIfAbsent(day, () => <String>{}).add(pId);
        if (solvedIds.add(pId)) {
          if (pRating != null) {
            ratingDistribution[pRating] =
                (ratingDistribution[pRating] ?? 0) + 1;
          }
          solvedProblemsMap[pId] = SolvedProblemItem(
            contestId: pContestId,
            index: pIndex,
            name: pName,
            rating: pRating,
            tags: tags,
            solvedAt: dt,
          );
        } else {
          // Keep the earliest AC time for solvedProblems list? Or latest?
          // Latest AC is fine, or keep most recent (submissions are newest-first).
        }
      }

      // Live vs practice contest tracking
      final participantType =
          (s['author']?['participantType'] ?? '').toString();
      final subCid = (s['contestId'] as num?)?.toInt();
      if (subCid != null) {
        if (participantType == 'CONTESTANT') {
          if (isAc) {
            final relSec = (s['relativeTimeSeconds'] as num?)?.toInt() ?? 0;
            final mins = math.max(0, (relSec / 60).round());
            final map = liveSolvesByContest.putIfAbsent(subCid, () => {});
            // Keep earliest AC time if user resubmitted during contest
            if (!map.containsKey(pIndex) || mins < map[pIndex]!) {
              map[pIndex] = mins;
            }
          } else if (contestNames.containsKey(subCid)) {
            final entry = failedContestProblems.putIfAbsent(
              pId,
              () => {
                'contestId': subCid,
                'contestName': contestNames[subCid]!,
                'index': pIndex,
                'name': pName,
                'rating': pRating,
                'tags': tags,
                'attempts': 0,
                'lastVerdict': s['verdict'],
              },
            );
            entry['attempts'] = (entry['attempts'] as int) + 1;
          }
        } else if (participantType == 'PRACTICE' && isAc) {
          practiceSolvesByContest.putIfAbsent(subCid, () => <String>{}).add(pIndex);
        }
      }
    }

    // Format liveContestSolves & contestUpsolves
    final formattedLiveSolves = <int, List<Map<String, dynamic>>>{};
    liveSolvesByContest.forEach((cid, indexToMin) {
      final list = indexToMin.entries
          .map((e) => {'index': e.key, 'minutes': e.value})
          .toList()
        ..sort((a, b) =>
            (a['index'] as String).compareTo(b['index'] as String));
      formattedLiveSolves[cid] = list;
    });

    final formattedUpsolves = <int, List<String>>{};
    practiceSolvesByContest.forEach((cid, practiceIndices) {
      final liveSet = liveSolvesByContest[cid]?.keys.toSet() ?? <String>{};
      final upsolved = practiceIndices.difference(liveSet).toList()..sort();
      if (upsolved.isNotEmpty) {
        formattedUpsolves[cid] = upsolved;
      }
    });

    // Build Upsolve Queue: contest problems attempted live that remain UNSOLVED
    final upsolveTargets = <UpsolveTarget>[];
    failedContestProblems.forEach((pId, info) {
      if (!solvedIds.contains(pId)) {
        upsolveTargets.add(UpsolveTarget(
          contestId: info['contestId'] as int,
          contestName: info['contestName'] as String,
          index: info['index'] as String,
          name: info['name'] as String,
          rating: info['rating'] as int?,
          tags: List<String>.from(info['tags'] as List),
          failedAttempts: info['attempts'] as int,
          lastVerdict: info['lastVerdict']?.toString(),
        ));
      }
    });
    upsolveTargets.sort((a, b) => b.contestId.compareTo(a.contestId));

    // Daily activity & streaks
    final dailyActivity = <DateTime, DailyActivity>{};
    daySubCounts.forEach((day, count) {
      dailyActivity[day] = DailyActivity(
        totalSubmissions: count,
        uniqueSolved: daySolvedSets[day]?.length ?? 0,
      );
    });
    final streaks = computeStreaks(dailyActivity);

    // Topic Mastery Engine
    final topicStats = computeTopicMastery(submissions, userRating: userRating);

    // Strongest topics: require >= 3 unique solved problems & sorted by masteryScore desc
    final strongest = topicStats.where((t) => t.uniqueSolved >= 3).toList()
      ..sort((a, b) => b.masteryScore.compareTo(a.masteryScore));

    // Weakest topics: require >= 4 unique attempted problems (fallback >= 2 for beginners)
    var weakPool = topicStats.where((t) => t.uniqueAttempted >= 4).toList();
    if (weakPool.length < 3) {
      weakPool = topicStats.where((t) => t.uniqueAttempted >= 2).toList();
    }
    weakPool.sort((a, b) {
      // Prioritize lower solveRate, then lower masteryScore
      final cmp = a.solveRate.compareTo(b.solveRate);
      return cmp != 0 ? cmp : a.masteryScore.compareTo(b.masteryScore);
    });

    // Ensure no overlap between strongest and weakest
    final strongestSet = strongest.take(3).map((e) => e.tag).toSet();
    final weakest =
        weakPool.where((t) => !strongestSet.contains(t.tag)).take(3).toList();

    final solvedProblems = solvedProblemsMap.values.toList()
      ..sort((a, b) => b.solvedAt.compareTo(a.solvedAt));

    return CfProfileData(
      handle: handle,
      userInfo: userInfo,
      submissions: submissions,
      ratingHistory: ratingHistory,
      loadedAt: DateTime.now(),
      uniqueSolvedCount: solvedIds.length,
      solvedIds: solvedIds,
      ratingDistribution: ratingDistribution,
      topicStats: topicStats,
      strongestTopics: strongest.take(3).toList(),
      weakestTopics: weakest,
      solvedProblems: solvedProblems,
      dailyActivity: dailyActivity,
      currentStreak: streaks.current,
      longestStreak: streaks.longest,
      solvedToday: streaks.todaySolved,
      liveContestSolves: formattedLiveSolves,
      contestUpsolves: formattedUpsolves,
      upsolveTargets: upsolveTargets,
    );
  }

  /// Honest Topic Mastery formula:
  /// - Deduplicates by unique problem ID (no double-counting ACs).
  /// - Volume Confidence: uniqueSolved / (uniqueSolved + 8) so 1 solved != 100%.
  /// - Bayesian Solve Reliability: (uniqueSolved + 1) / (uniqueAttempted + 3).
  /// - Difficulty Credit: blends absolute & relative difficulty solved vs user rating.
  /// - Requires >= 3 unique solved problems to exit "Unproven".
  static List<TopicMastery> computeTopicMastery(
    List<dynamic> submissions, {
    int userRating = 1200,
  }) {
    final attemptedByTag = <String, Set<String>>{};
    final solvedByTag = <String, Set<String>>{};
    final solvedRatingsByTag = <String, Map<String, int>>{};
    final acSubsByTag = <String, int>{};
    final totalSubsByTag = <String, int>{};

    for (final s in submissions) {
      final problem = s['problem'];
      if (problem == null) continue;
      final pId = problemKey(problem);
      final isAc = s['verdict'] == 'OK';
      final rating = (problem['rating'] as num?)?.toInt();
      final tags = problem['tags'] as List? ?? [];

      for (final rawTag in tags) {
        final tag = rawTag.toString();
        totalSubsByTag[tag] = (totalSubsByTag[tag] ?? 0) + 1;
        attemptedByTag.putIfAbsent(tag, () => <String>{}).add(pId);
        if (isAc) {
          acSubsByTag[tag] = (acSubsByTag[tag] ?? 0) + 1;
          solvedByTag.putIfAbsent(tag, () => <String>{}).add(pId);
          if (rating != null) {
            solvedRatingsByTag.putIfAbsent(tag, () => <String, int>{})[pId] =
                rating;
          }
        }
      }
    }

    final benchmarkRating = math.max(userRating, 1200).toDouble();
    final results = <TopicMastery>[];

    attemptedByTag.forEach((tag, attemptedSet) {
      final uniqueAttempted = attemptedSet.length;
      final uniqueSolved = solvedByTag[tag]?.length ?? 0;
      final acSubs = acSubsByTag[tag] ?? 0;
      final totalSubs = totalSubsByTag[tag] ?? 1;

      final ratingsList = solvedRatingsByTag[tag]?.values.toList() ?? [];
      final avgDiff = ratingsList.isEmpty
          ? 0
          : (ratingsList.reduce((a, b) => a + b) / ratingsList.length).round();
      final maxDiff =
          ratingsList.isEmpty ? 0 : ratingsList.reduce(math.max);

      final rawSolveRatio =
          uniqueAttempted == 0 ? 0.0 : uniqueSolved / uniqueAttempted;
      final subAcc = totalSubs == 0 ? 0.0 : acSubs / totalSubs;

      // Bayesian-smoothed solve reliability (1/1 -> 50%, 10/10 -> 84.6%, 0/1 -> 25%)
      final solveRate = (uniqueSolved + 1.0) / (uniqueAttempted + 3.0);

      // Volume confidence saturation: 1 solved -> 11%, 8 -> 50%, 24 -> 75%, 50 -> 86%
      final volumeConfidence =
          uniqueSolved == 0 ? 0.0 : uniqueSolved / (uniqueSolved + 8.0);

      // Difficulty factor (0.25..1.0) blending relative-to-user and absolute tier
      double difficultyScore = 0.35;
      if (avgDiff > 0) {
        final rel = (avgDiff / (benchmarkRating + 150.0)).clamp(0.2, 1.0);
        final abs = ((avgDiff - 600.0) / 1800.0).clamp(0.15, 1.0);
        difficultyScore = 0.6 * rel + 0.4 * abs;
      }

      final masteryScore = uniqueSolved == 0
          ? 0.0
          : (100.0 *
                  volumeConfidence *
                  (0.55 * solveRate + 0.45 * difficultyScore))
              .clamp(0.0, 100.0);

      final String level;
      if (uniqueSolved < 3) {
        level = 'Unproven';
      } else if (masteryScore >= 75) {
        level = 'Master';
      } else if (masteryScore >= 58) {
        level = 'Strong';
      } else if (masteryScore >= 40) {
        level = 'Proficient';
      } else if (masteryScore >= 22) {
        level = 'Developing';
      } else {
        level = 'Beginner';
      }

      results.add(TopicMastery(
        tag: tag,
        uniqueSolved: uniqueSolved,
        uniqueAttempted: uniqueAttempted,
        acSubmissions: acSubs,
        totalSubmissions: totalSubs,
        avgDifficulty: avgDiff,
        maxDifficulty: maxDiff,
        solveRate: solveRate,
        rawSolveRatio: rawSolveRatio,
        submissionAccuracy: subAcc,
        masteryScore: masteryScore,
        masteryLevel: level,
      ));
    });

    results.sort((a, b) => b.uniqueAttempted.compareTo(a.uniqueAttempted));
    return results;
  }

  static ({int current, int longest, int todaySolved}) computeStreaks(
    Map<DateTime, DailyActivity> dailyActivity, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final solvedDays = dailyActivity.entries
        .where((e) => e.value.uniqueSolved > 0)
        .map((e) => e.key)
        .toSet();

    final todaySolved = dailyActivity[today]?.uniqueSolved ?? 0;

    // Current streak: count backwards from today (or yesterday if not yet solved today)
    int current = 0;
    DateTime cursor = solvedDays.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (solvedDays.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Longest streak across all history
    final sorted = solvedDays.toList()..sort();
    int longest = 0;
    int run = 0;
    DateTime? prev;
    for (final d in sorted) {
      if (prev != null && d.difference(prev).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > longest) longest = run;
      prev = d;
    }

    return (current: current, longest: longest, todaySolved: todaySolved);
  }

  /// Genuine post-contest debrief separating CONTESTANT live solves from PRACTICE upsolves,
  /// aligned against the contest's full problem list (A, B, C, D, E...).
  static ContestDebrief computeContestDebrief({
    required int contestId,
    required String contestName,
    required List<dynamic> submissions,
    required List<dynamic> ratingHistory,
    List<Map<String, dynamic>>? contestProblems,
    int durationSeconds = 7200,
  }) {
    Map<String, dynamic>? ratingData;
    for (final h in ratingHistory) {
      if ((h['contestId'] as num?)?.toInt() == contestId) {
        ratingData = Map<String, dynamic>.from(h as Map);
        break;
      }
    }

    final liveSubs = submissions
        .where((s) =>
            (s['contestId'] as num?)?.toInt() == contestId &&
            s['author']?['participantType'] == 'CONTESTANT')
        .toList()
      ..sort((a, b) => ((a['creationTimeSeconds'] as num?)?.toInt() ?? 0)
          .compareTo((b['creationTimeSeconds'] as num?)?.toInt() ?? 0));

    final practiceAcs = <String>{};
    for (final s in submissions) {
      if ((s['contestId'] as num?)?.toInt() == contestId &&
          s['author']?['participantType'] == 'PRACTICE' &&
          s['verdict'] == 'OK') {
        final idx = s['problem']?['index']?.toString();
        if (idx != null) practiceAcs.add(idx);
      }
    }

    // Seed all known contest problems (from contest.standings + user's submissions)
    final metaByIndex = <String, Map<String, dynamic>>{};
    if (contestProblems != null) {
      for (final p in contestProblems) {
        final idx = (p['index'] ?? '?').toString();
        metaByIndex[idx] = {
          'index': idx,
          'name': (p['name'] ?? 'Problem $idx').toString(),
          'rating': (p['rating'] as num?)?.toInt(),
          'tags': (p['tags'] as List? ?? []).map((t) => t.toString()).toList(),
        };
      }
    }
    for (final s in liveSubs) {
      final p = s['problem'];
      if (p == null) continue;
      final idx = (p['index'] ?? '?').toString();
      metaByIndex.putIfAbsent(
        idx,
        () => {
          'index': idx,
          'name': (p['name'] ?? 'Problem $idx').toString(),
          'rating': (p['rating'] as num?)?.toInt(),
          'tags': (p['tags'] as List? ?? []).map((t) => t.toString()).toList(),
        },
      );
    }

    final liveWrongVerdicts = <String, int>{};
    final timeline = <ContestTimelineEvent>[];
    final perProblemLive = <String, List<dynamic>>{};
    final failedDifficulties = <String, int>{};

    for (final s in liveSubs) {
      final idx = (s['problem']?['index'] ?? '?').toString();
      perProblemLive.putIfAbsent(idx, () => []).add(s);

      final relSec = (s['relativeTimeSeconds'] as num?)?.toInt() ?? 0;
      final mins = math.max(0, (relSec / 60).round());
      final verdict = (s['verdict'] ?? 'UNKNOWN').toString();
      final isAc = verdict == 'OK';

      timeline.add(ContestTimelineEvent(
        problemIndex: idx,
        minutes: mins,
        isAc: isAc,
        verdict: verdict,
      ));

      if (!isAc) {
        liveWrongVerdicts[verdict] = (liveWrongVerdicts[verdict] ?? 0) + 1;
        final pRating = (s['problem']?['rating'] as num?)?.toInt();
        if (pRating != null) {
          final rk = pRating.toString();
          failedDifficulties[rk] = (failedDifficulties[rk] ?? 0) + 1;
        }
      }
    }

    final sortedIndices = metaByIndex.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    final problemRecords = <ContestSolveRecord>[];
    final solveTimes = <int>[];
    int totalWrongOnSolved = 0;

    for (final idx in sortedIndices) {
      final meta = metaByIndex[idx]!;
      final subs = perProblemLive[idx] ?? [];
      bool solvedLive = false;
      int? solveMinutes;
      int wrongBeforeAc = 0;
      String? lastVerdict;
      int? failedOnTest;

      for (final s in subs) {
        final v = (s['verdict'] ?? 'UNKNOWN').toString();
        if (v == 'OK') {
          if (!solvedLive) {
            solvedLive = true;
            final relSec = (s['relativeTimeSeconds'] as num?)?.toInt() ?? 0;
            solveMinutes = math.max(0, (relSec / 60).round());
            solveTimes.add(solveMinutes);
          }
          lastVerdict = 'OK';
        } else {
          if (!solvedLive) {
            wrongBeforeAc++;
            lastVerdict = v;
            final passed = (s['passedTestCount'] as num?)?.toInt();
            if (passed != null) failedOnTest = passed + 1;
          }
        }
      }

      if (solvedLive) {
        totalWrongOnSolved += wrongBeforeAc;
      }

      final isUpsolved = !solvedLive && practiceAcs.contains(idx);

      problemRecords.add(ContestSolveRecord(
        index: idx,
        name: meta['name'] as String,
        rating: meta['rating'] as int?,
        tags: List<String>.from(meta['tags'] as List),
        solvedLive: solvedLive,
        upsolved: isUpsolved,
        liveAttempts: subs.length,
        wrongBeforeAc: wrongBeforeAc,
        solveMinutes: solveMinutes,
        lastLiveVerdict: lastVerdict,
        failedOnTest: failedOnTest,
      ));
    }

    solveTimes.sort();
    int? firstSolveMin = solveTimes.isNotEmpty ? solveTimes.first : null;
    int? longestGap;
    if (solveTimes.isNotEmpty) {
      longestGap = solveTimes.first;
      for (int i = 1; i < solveTimes.length; i++) {
        longestGap = math.max(longestGap!, solveTimes[i] - solveTimes[i - 1]);
      }
      final durationMin = math.max(60, (durationSeconds / 60).round());
      final tailGap = math.max(0, durationMin - solveTimes.last);
      longestGap = math.max(longestGap!, tailGap);
    }

    // Recommend the #1 next upsolve: prefer attempted-but-unsolved, else first not-solved problem
    ContestSolveRecord? nextUpsolve;
    for (final p in problemRecords) {
      if (!p.solvedLive && !p.upsolved && p.liveAttempts > 0) {
        nextUpsolve = p;
        break;
      }
    }
    if (nextUpsolve == null) {
      for (final p in problemRecords) {
        if (!p.solvedLive && !p.upsolved) {
          nextUpsolve = p;
          break;
        }
      }
    }

    final int? rank = (ratingData?['rank'] as num?)?.toInt();
    final int? oldR = (ratingData?['oldRating'] as num?)?.toInt();
    final int? newR = (ratingData?['newRating'] as num?)?.toInt();
    final int? delta = (oldR != null && newR != null) ? newR - oldR : null;

    final firstAc = problemRecords
        .where((p) => p.solvedLive && p.solveMinutes != null)
        .toList()
      ..sort((a, b) => a.solveMinutes!.compareTo(b.solveMinutes!));

    final aiPayload = <String, dynamic>{
      'contest_id': contestId,
      'solved_first': firstAc.isEmpty
          ? null
          : {
              'problem': firstAc.first.index,
              'name': firstAc.first.name,
              'minutes': firstAc.first.solveMinutes,
            },
      'failed_difficulties': failedDifficulties,
      'mistakes': liveWrongVerdicts,
      'contest_info': ratingData == null
          ? null
          : {
              'rank': rank,
              'rating_change': delta,
              'new_rating': newR,
              'live_solved': problemRecords.where((p) => p.solvedLive).length,
              'wrong_on_solved': totalWrongOnSolved,
              'next_upsolve': nextUpsolve?.index,
            },
    };

    return ContestDebrief(
      contestId: contestId,
      contestName: contestName,
      durationMinutes: math.max(60, (durationSeconds / 60).round()),
      rank: rank,
      oldRating: oldR,
      newRating: newR,
      delta: delta,
      problems: problemRecords,
      timeline: timeline,
      liveWrongVerdicts: liveWrongVerdicts,
      liveSolvedCount: problemRecords.where((p) => p.solvedLive).length,
      upsolvedCount: problemRecords.where((p) => p.upsolved).length,
      totalLiveSubmissions: liveSubs.length,
      totalWrongOnSolved: totalWrongOnSolved,
      firstSolveMinutes: firstSolveMin,
      longestDrySpellMinutes: longestGap,
      recommendedUpsolve: nextUpsolve,
      aiAnalysisPayload: aiPayload,
    );
  }
}
