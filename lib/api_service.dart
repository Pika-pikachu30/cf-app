import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'services/cf_repository.dart';
import 'services/sse_stream.dart';

class CPStatsAggregator {
  static const String baseUrl = "https://codeforces.com/api";

  static Future<List<dynamic>> fetchAllSubmissions(String handle) async {
    final url = Uri.parse("$baseUrl/user.status?handle=$handle&from=1");
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (data['status'] == 'OK') {
        return data['result'];
      }
    }
    return [];
  }

  static Map<String, dynamic> analyzeLifetimePerformance(
      List<dynamic> allSubs) {
    return ApiService.analyzeLifetimePerformance(allSubs);
  }
}

class CodeforcesService {
  static const String baseUrl = "https://codeforces.com/api";

  static Future<List<Map<String, dynamic>>> getRecentContests(
      String handle) async {
    final response =
        await http.get(Uri.parse("$baseUrl/user.rating?handle=$handle"));
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (data['status'] == 'OK') {
        final List results = data['result'];
        return results.reversed
            .take(4)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getRecentSubmissions(
      String handle) async {
    final response = await http
        .get(Uri.parse("$baseUrl/user.status?handle=$handle&from=1&count=20"));
    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (data['status'] == 'OK') {
        return (data['result'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    }
    return [];
  }
}

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static Map<String, dynamic>? _cachedProblemSet;
  static final Map<String, Map<String, dynamic>> _mentorProfileCache = {};

  // ===========================================================================
  // AUTH TOKEN & ERROR HELPERS
  // ===========================================================================

  static Future<String?> getAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token');
  }

  static Future<void> saveAuthToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
  }

  static Future<Map<String, String>> _authHeaders() async {
    final token = await getAuthToken();
    return {
      "Content-Type": "application/json",
      if (token != null && token.isNotEmpty) "Authorization": "Bearer $token",
    };
  }

  static String _extractErrorDetail(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) {
          return detail;
        }
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] != null) {
            return first['msg'].toString();
          }
        }
      }
    } catch (_) {}
    return fallback;
  }

  // ===========================================================================
  // AUTH & USER DATA METHODS
  // ===========================================================================

  static Future<Map<String, dynamic>> login(
      String email, String password) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/login"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "email": email.trim(),
              "password": password,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(res.body));
        final token = data['token'] as String?;
        if (token != null && token.isNotEmpty) {
          await saveAuthToken(token);
        }
        return {
          "ok": true,
          "token": token,
          "email": data['email'] ?? email.trim(),
          "handle": data['handle'] ?? data['codeforces_handle'],
        };
      }

      return {
        "ok": false,
        "error": _extractErrorDetail(res.body, "Invalid credentials"),
      };
    } catch (e) {
      return {
        "ok": false,
        "error": "Unable to connect to server ($baseUrl)",
      };
    }
  }

  static Future<Map<String, dynamic>> register(
      String email, String password) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/register"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "email": email.trim(),
              "password": password,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200 || res.statusCode == 201) {
        return {"ok": true, "message": "Registration successful"};
      }

      return {
        "ok": false,
        "message": _extractErrorDetail(res.body, "Registration failed"),
      };
    } catch (e) {
      return {
        "ok": false,
        "message": "Unable to connect to server ($baseUrl)",
      };
    }
  }

  static Future<Map<String, dynamic>> verifySession() async {
    final token = await getAuthToken();
    if (token == null || token.isEmpty) {
      return {"status": "unauthorized"};
    }

    try {
      final res = await http
          .get(
            Uri.parse("$baseUrl/me"),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(res.body));
        return {
          "status": "ok",
          "email": data['email'],
          "handle": data['handle'],
        };
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        await logout();
        return {"status": "unauthorized"};
      }
      return {"status": "offline"};
    } catch (_) {
      return {"status": "offline"};
    }
  }

  static Future<void> logout() async {
    _cachedProblemSet = null;
    _mentorProfileCache.clear();
    CfRepository.invalidate();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  static Future<Map<String, dynamic>> saveHandle(String handle) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/save_handle"),
            headers: await _authHeaders(),
            body: jsonEncode({"handle": handle.trim()}),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(res.body));
        return {
          "ok": true,
          "handle": data['handle'] ?? handle.trim(),
        };
      }

      return {
        "ok": false,
        "error": _extractErrorDetail(
          res.body,
          "Failed to save handle (HTTP ${res.statusCode})",
        ),
      };
    } catch (e) {
      return {
        "ok": false,
        "error": "Unable to connect to server ($baseUrl)",
      };
    }
  }

  // ===========================================================================
  // SERVER-SIDE AI ENDPOINTS (No client-side API keys)
  // ===========================================================================

  static Stream<String> streamProblemSummary(
      String name, int contestId, String index) async* {
    final headers = await _authHeaders();
    yield* streamSsePost(
      url: "$baseUrl/ai/problem-summary/stream",
      headers: headers,
      body: jsonEncode({
        "name": name,
        "contestId": contestId,
        "index": index,
      }),
    );
  }

  static Stream<String> streamAiHint({
    required String problemName,
    required int contestId,
    required String index,
    required List<dynamic> tags,
    required int rating,
    required String userQuery,
    required List<Map<String, String>> previousChatHistory,
    String? tutorialContext,
  }) async* {
    final headers = await _authHeaders();
    yield* streamSsePost(
      url: "$baseUrl/ai/hint/stream",
      headers: headers,
      body: jsonEncode({
        "problemName": problemName,
        "contestId": contestId,
        "index": index,
        "tags": tags,
        "rating": rating,
        "userQuery": userQuery,
        "history": previousChatHistory,
        "tutorialContext": tutorialContext,
      }),
    );
  }

  static Stream<String> streamAiContestStrategy(
    String handle,
    int contestID, {
    Map<String, dynamic>? precomputedAnalysis,
  }) async* {
    final analysis =
        precomputedAnalysis ?? await generateContestAnalysis(handle, contestID);
    final headers = await _authHeaders();
    yield* streamSsePost(
      url: "$baseUrl/ai/contest-strategy/stream",
      headers: headers,
      body: jsonEncode({
        "handle": handle,
        "contestId": contestID,
        "analysis": analysis,
      }),
    );
  }

  static Stream<String> streamChatWithAiMentor({
    required String handle,
    required String userMessage,
    List<Map<String, String>> previousChats = const [],
  }) async* {
    Map<String, dynamic>? cached = _mentorProfileCache[handle];
    if (cached == null) {
      final results = await Future.wait([
        CodeforcesService.getRecentContests(handle),
        CPStatsAggregator.fetchAllSubmissions(handle),
      ]);
      final recentContests = results[0] as List<Map<String, dynamic>>;
      final allSubmissions = results[1];
      final recentSubs = allSubmissions.take(20).map((s) {
        final problem = s['problem'] as Map? ?? {};
        return {
          "name": problem['name'] ?? 'Unknown',
          "rating": problem['rating'] ?? 'Unrated',
          "verdict": s['verdict'] ?? 'UNKNOWN',
        };
      }).toList();
      final lifetimeStats = analyzeLifetimePerformance(allSubmissions);

      cached = {
        "recentContests": recentContests,
        "recentSubmissions": recentSubs,
        "lifetimeStats": lifetimeStats,
      };
      _mentorProfileCache[handle] = cached;
    }

    final headers = await _authHeaders();
    yield* streamSsePost(
      url: "$baseUrl/ai/mentor/stream",
      headers: headers,
      body: jsonEncode({
        "handle": handle,
        "userMessage": userMessage,
        "history": previousChats,
        "recentContests": cached["recentContests"],
        "recentSubmissions": cached["recentSubmissions"],
        "lifetimeStats": cached["lifetimeStats"],
      }),
    );
  }

  static Future<String> getProblemSummary(
      String name, int contestId, String index) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/ai/problem-summary"),
            headers: await _authHeaders(),
            body: jsonEncode({
              "name": name,
              "contestId": contestId,
              "index": index,
            }),
          )
          .timeout(const Duration(seconds: 125));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return (data['summary'] as String?) ?? "Could not generate summary.";
      }
      return _extractErrorDetail(
        res.body,
        "Error loading summary. Please read the full statement on Codeforces.",
      );
    } catch (e) {
      return "Error loading summary. Please read the full statement on Codeforces.";
    }
  }

  static Future<List<Map<String, dynamic>>> getAiRecommendations(
      List<dynamic> candidates,
      List<String> weakTags,
      int currentRating) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/ai/recommendations"),
            headers: await _authHeaders(),
            body: jsonEncode({
              "candidates": candidates,
              "weakTags": weakTags,
              "currentRating": currentRating,
            }),
          )
          .timeout(const Duration(seconds: 125));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final list = data['recommendations'] as List? ?? [];
        return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      debugPrint("AI Recommendation server error: ${res.statusCode} ${res.body}");
      return [];
    } catch (e) {
      debugPrint("AI Recommendation Error: $e");
      return [];
    }
  }

  static Future<String?> getScrapedTutorial(int contestId, String index) async {
    try {
      final res = await http
          .get(Uri.parse(
              "$baseUrl/get_tutorial?contestId=$contestId&index=$index"))
          .timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data.containsKey('tutorial') &&
            data['tutorial'] != null &&
            data['tutorial'].toString().isNotEmpty) {
          return data['tutorial'].toString();
        }
      }
    } catch (e) {
      debugPrint("Backend Tutorial Scraper Error: $e");
    }
    return null;
  }

  static Future<String> getRealAiHint({
    required String problemName,
    required int contestId,
    required String index,
    required List<dynamic> tags,
    required int rating,
    required String userQuery,
    required List<Map<String, String>> previousChatHistory,
    String? tutorialContext,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse("$baseUrl/ai/hint"),
            headers: await _authHeaders(),
            body: jsonEncode({
              "problemName": problemName,
              "contestId": contestId,
              "index": index,
              "tags": tags,
              "rating": rating,
              "userQuery": userQuery,
              "history": previousChatHistory,
              "tutorialContext": tutorialContext,
            }),
          )
          .timeout(const Duration(seconds: 125));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return (data['reply'] as String?) ??
            "Try breaking the problem into smaller sub-tasks.";
      }
      return _extractErrorDetail(
        res.body,
        "Unable to generate a hint right now (HTTP ${res.statusCode}).",
      );
    } catch (e) {
      debugPrint("AI Hint Error: $e");
      return "Connection error. Make sure the backend server is running.";
    }
  }

  static Future<String> generateAiContestStrategy(
      String handle, int contestID,
      {Map<String, dynamic>? precomputedAnalysis}) async {
    try {
      final analysis = precomputedAnalysis ??
          await generateContestAnalysis(handle, contestID);

      final res = await http
          .post(
            Uri.parse("$baseUrl/ai/contest-strategy"),
            headers: await _authHeaders(),
            body: jsonEncode({
              "handle": handle,
              "contestId": contestID,
              "analysis": analysis,
            }),
          )
          .timeout(const Duration(seconds: 125));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return (data['strategy'] as String?) ?? "No strategy generated.";
      }
      return _extractErrorDetail(
        res.body,
        "AI strategy unavailable (HTTP ${res.statusCode}).",
      );
    } catch (e) {
      debugPrint("AI Contest Strategy Error: $e");
      return "Could not load AI strategy. Your contest statistics above are still up to date.";
    }
  }

  static Future<String> chatWithAiMentor({
    required String handle,
    required String userMessage,
    List<Map<String, String>> previousChats = const [],
  }) async {
    try {
      Map<String, dynamic>? cached = _mentorProfileCache[handle];
      if (cached == null) {
        final results = await Future.wait([
          CodeforcesService.getRecentContests(handle),
          CPStatsAggregator.fetchAllSubmissions(handle),
        ]);
        final recentContests = results[0] as List<Map<String, dynamic>>;
        final allSubmissions = results[1];
        final recentSubs = allSubmissions.take(20).map((s) {
          final problem = s['problem'] as Map? ?? {};
          return {
            "name": problem['name'] ?? 'Unknown',
            "rating": problem['rating'] ?? 'Unrated',
            "verdict": s['verdict'] ?? 'UNKNOWN',
          };
        }).toList();
        final lifetimeStats = analyzeLifetimePerformance(allSubmissions);

        cached = {
          "recentContests": recentContests,
          "recentSubmissions": recentSubs,
          "lifetimeStats": lifetimeStats,
        };
        _mentorProfileCache[handle] = cached;
      }

      final res = await http
          .post(
            Uri.parse("$baseUrl/ai/mentor"),
            headers: await _authHeaders(),
            body: jsonEncode({
              "handle": handle,
              "userMessage": userMessage,
              "history": previousChats,
              "recentContests": cached["recentContests"],
              "recentSubmissions": cached["recentSubmissions"],
              "lifetimeStats": cached["lifetimeStats"],
            }),
          )
          .timeout(const Duration(seconds: 125));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return (data['reply'] as String?) ?? "Let's improve step by step.";
      }
      return _extractErrorDetail(
        res.body,
        "Mentor unavailable right now (HTTP ${res.statusCode}).",
      );
    } catch (e) {
      debugPrint("AI Mentor Error: $e");
      return "Connection error. Make sure the backend server is running.";
    }
  }

  // ===========================================================================
  // RATING PREDICTION
  // ===========================================================================

  static Future<int?> getUserRating(String handle) async {
    try {
      final response = await http.get(
          Uri.parse("https://codeforces.com/api/user.info?handles=$handle"));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['result'].isNotEmpty) {
          return data['result'][0]['rating'];
        }
      }
    } catch (e) {
      debugPrint("Error fetching user rating: $e");
    }
    return null;
  }

  static Future<Map<String, dynamic>> predictRatingChange({
    required int currentRating,
    required int rank,
    required String division,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse("$baseUrl/predict-rating"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "currentRating": currentRating,
              "rank": rank,
              "division": division,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body));
      } else {
        debugPrint("Predict rating server error: ${response.body}");
        return _predictionError(_extractErrorDetail(
            response.body, "Server returned ${response.statusCode}"));
      }
    } catch (e) {
      debugPrint("Predict rating error: $e");
      return _predictionError("Failed to connect to server");
    }
  }

  static Future<Map<String, dynamic>> predictRatingChangeFromContest({
    required int contestId,
    required int currentRating,
    int? rank,
    String? handle,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse("$baseUrl/predict-contest-rating"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "contestId": contestId,
              "currentRating": currentRating,
              if (rank != null && rank > 0) "rank": rank,
              if (handle != null && handle.trim().isNotEmpty)
                "handle": handle.trim(),
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body));
      }
      return _predictionError(_extractErrorDetail(
          response.body, "Server returned ${response.statusCode}"));
    } catch (e) {
      debugPrint('predictRatingChangeFromContest error: $e');
      return _predictionError("Failed to connect to server");
    }
  }

  static Map<String, dynamic> _predictionError(String msg) => {
        'delta': 0,
        'performance': 0,
        'newRating': 0,
        'error': msg,
      };

  static Future<Map<String, Map<String, dynamic>>> fetchUsersBatch(
      List<String> handles) async {
    final cleaned = handles
        .map((h) => h.trim())
        .where((h) => h.isNotEmpty)
        .toSet()
        .toList();
    if (cleaned.isEmpty) return {};

    try {
      final joined = cleaned.map(Uri.encodeComponent).join(';');
      final res = await http
          .get(Uri.parse("https://codeforces.com/api/user.info?handles=$joined"))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['status'] == 'OK') {
          final map = <String, Map<String, dynamic>>{};
          for (final u in (data['result'] as List)) {
            final user = Map<String, dynamic>.from(u as Map);
            final h = (user['handle'] as String).toLowerCase();
            map[h] = user;
          }
          return map;
        }
      }
    } catch (e) {
      debugPrint("Batch user.info error: $e");
    }
    return {};
  }

  static Future<({List<Map<String, dynamic>> problems, int durationSeconds})>
      fetchContestProblems(int contestId) async {
    try {
      final response = await http
          .get(Uri.parse(
              'https://codeforces.com/api/contest.standings?contestId=$contestId&from=1&count=1'))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK') {
          final result = data['result'];
          final contest = result['contest'] as Map? ?? {};
          final duration = (contest['durationSeconds'] as num?)?.toInt() ?? 7200;
          final problems = (result['problems'] as List? ?? [])
              .map((p) => Map<String, dynamic>.from(p as Map))
              .toList();
          return (problems: problems, durationSeconds: duration);
        }
      }
    } catch (e) {
      debugPrint("Contest problems fetch error: $e");
    }
    return (problems: <Map<String, dynamic>>[], durationSeconds: 7200);
  }

  // ===========================================================================
  // FAST O(N) PROBLEM SET FETCHING (No UI-blocking O(N*M) loop)
  // ===========================================================================

  static Future<Map<String, dynamic>> fetchProblemSet(
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedProblemSet != null) {
      return _cachedProblemSet!;
    }

    final prefs = await SharedPreferences.getInstance();
    final cachedData = prefs.getString('cached_problem_set');
    final lastFetchTimestamp = prefs.getInt('last_problem_fetch_time') ?? 0;
    final lastSavedContestId = prefs.getInt('last_saved_contest_id') ?? 0;

    final now = DateTime.now();
    final lastFetchDate =
        DateTime.fromMillisecondsSinceEpoch(lastFetchTimestamp);

    bool isDifferentDay = now.year != lastFetchDate.year ||
        now.month != lastFetchDate.month ||
        now.day != lastFetchDate.day;

    int latestContestId = lastSavedContestId;
    if (forceRefresh || isDifferentDay || cachedData == null) {
      try {
        final contestRes = await http
            .get(Uri.parse("https://codeforces.com/api/contest.list?gym=false"))
            .timeout(const Duration(seconds: 5));

        if (contestRes.statusCode == 200) {
          final Map<String, dynamic> data = jsonDecode(contestRes.body);
          final List contests = data['result'];
          final finished = contests.where((c) => c['phase'] == 'FINISHED');
          if (finished.isNotEmpty) latestContestId = finished.first['id'];
        }
      } catch (e) {
        debugPrint("Contest check failed: $e");
      }
    }

    bool needsRefresh = forceRefresh ||
        isDifferentDay ||
        (latestContestId > lastSavedContestId) ||
        cachedData == null;

    if (!needsRefresh) {
      final decoded = Map<String, dynamic>.from(jsonDecode(cachedData));
      _cachedProblemSet = decoded;
      return decoded;
    }

    try {
      final response = await http
          .get(Uri.parse("https://codeforces.com/api/problemset.problems"))
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final Map<String, dynamic> fullData = jsonDecode(response.body);
        final List problems = fullData['result']['problems'] as List;

        // O(N) linear filter: keep recent contests and essential fields only
        final filteredProbs = <Map<String, dynamic>>[];
        for (final p in problems) {
          final cid = p['contestId'];
          if (cid is int && cid > 1300) {
            filteredProbs.add({
              'contestId': cid,
              'index': p['index'],
              'name': p['name'],
              'rating': p['rating'],
              'tags': p['tags'] ?? const [],
            });
          }
        }

        final filteredResult = <String, dynamic>{
          "status": "OK",
          "result": {
            "problems": filteredProbs,
          },
        };

        _cachedProblemSet = filteredResult;
        await prefs.setString('cached_problem_set', jsonEncode(filteredResult));
        await prefs.setInt(
            'last_problem_fetch_time', now.millisecondsSinceEpoch);
        await prefs.setInt('last_saved_contest_id', latestContestId);

        return filteredResult;
      }
    } catch (e) {
      debugPrint("Problem set sync failed: $e");
    }

    if (cachedData != null) {
      final decoded = Map<String, dynamic>.from(jsonDecode(cachedData));
      _cachedProblemSet = decoded;
      return decoded;
    }
    return {};
  }

  // ===========================================================================
  // CODEFORCES API METHODS
  // ===========================================================================

  static Future<Map<String, dynamic>?> fetchCodeforcesUser(
      String handle) async {
    try {
      final url =
          "https://codeforces.com/api/user.info?handles=${Uri.encodeComponent(handle.trim())}";
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK' && (data['result'] as List).isNotEmpty) {
          return Map<String, dynamic>.from(data['result'][0]);
        }
      }
    } catch (e) {
      debugPrint("User Fetch Error: $e");
    }
    return null;
  }

  static Future<List<dynamic>> fetchSubmissions(String handle) async {
    try {
      final res = await http
          .get(
            Uri.parse(
                "https://codeforces.com/api/user.status?handle=${Uri.encodeComponent(handle.trim())}"),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return [];

      final data = json.decode(res.body);
      if (data['status'] != 'OK') return [];

      return data['result'];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>?> fetchLastContest(String handle) async {
    try {
      final url =
          "https://codeforces.com/api/user.rating?handle=${Uri.encodeComponent(handle.trim())}";
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK') {
          final results = data['result'] as List;
          if (results.isNotEmpty) {
            return Map<String, dynamic>.from(results.last);
          }
        }
      }
    } catch (e) {
      debugPrint("Fetch Last Contest Error: $e");
    }
    return null;
  }

  static Future<List<dynamic>> fetchRatingHistory(String handle) async {
    try {
      final url =
          "https://codeforces.com/api/user.rating?handle=${Uri.encodeComponent(handle.trim())}";
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK') {
          return data['result'] ?? [];
        }
      }
    } catch (e) {
      debugPrint("Fetch Rating History Error: $e");
    }
    return [];
  }

  static Future<List<dynamic>> fetchContestList() async {
    try {
      final url = "https://codeforces.com/api/contest.list?gym=false";
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK') {
          return data['result'] ?? [];
        }
      }
    } catch (e) {
      debugPrint("Fetch Contest List Error: $e");
    }
    return [];
  }

  static Future<Map<String, dynamic>?> fetchProblemMetadata(
      int contestId, String index) async {
    try {
      final response = await http
          .get(Uri.parse(
              'https://codeforces.com/api/contest.standings?contestId=$contestId&from=1&count=1'))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK') {
          List problems = data['result']['problems'];
          final problem = problems.firstWhere(
            (p) => p['index'].toString().toUpperCase() == index.toUpperCase(),
            orElse: () => null,
          );
          return problem != null ? Map<String, dynamic>.from(problem) : null;
        }
      }
    } catch (e) {
      debugPrint("Metadata Fetch Error: $e");
    }
    return null;
  }

  static Map<String, dynamic> analyzeLifetimePerformance(
      List<dynamic> allSubs) {
    final Map<String, Set<String>> tagAttempted = {};
    final Map<String, Set<String>> tagSolved = {};
    final Map<int, int> difficultyAC = {};
    final solvedIds = <String>{};

    for (var sub in allSubs) {
      final problem = sub['problem'];
      if (problem == null) continue;
      final List tags = problem['tags'] ?? [];
      final int? rating = problem['rating'];
      final bool isAC = sub['verdict'] == 'OK';
      final pId = "${problem['contestId']}-${problem['index']}";

      if (isAC && solvedIds.add(pId)) {
        if (rating != null) {
          difficultyAC[rating] = (difficultyAC[rating] ?? 0) + 1;
        }
      }

      for (var tag in tags) {
        final t = tag.toString();
        tagAttempted.putIfAbsent(t, () => <String>{}).add(pId);
        if (isAC) {
          tagSolved.putIfAbsent(t, () => <String>{}).add(pId);
        }
      }
    }

    final totalAC = solvedIds.length;

    // Rank weak tags by lowest unique-problem solve ratio (requiring >= 3 attempted)
    final candidateTags = tagAttempted.keys
        .where((t) => tagAttempted[t]!.length >= 3)
        .toList()
      ..sort((a, b) {
        final rateA = (tagSolved[a]?.length ?? 0) / tagAttempted[a]!.length;
        final rateB = (tagSolved[b]?.length ?? 0) / tagAttempted[b]!.length;
        return rateA.compareTo(rateB);
      });

    return {
      'total_submissions': allSubs.length,
      'total_solved': totalAC,
      'accuracy': allSubs.isEmpty
          ? '0.0'
          : (totalAC / allSubs.length * 100).toStringAsFixed(1),
      'hardest_solved': difficultyAC.keys.isNotEmpty
          ? difficultyAC.keys.reduce((a, b) => a > b ? a : b)
          : 0,
      'top_weak_tags': candidateTags.take(5).toList(),
    };
  }

  static Future<List<Map<String, dynamic>>> generateComprehensiveAnalysis({
    required String handle,
    required int contestId,
    List<dynamic>? submissions,
    List<dynamic>? history,
  }) async {
    final subs = submissions ?? await fetchSubmissions(handle);
    final ratingHist = history ?? await fetchRatingHistory(handle);

    Map<String, dynamic>? ratingData;
    try {
      ratingData = ratingHist.firstWhere((h) => h['contestId'] == contestId,
          orElse: () => null);
    } catch (e) {
      debugPrint("Rating history error: $e");
    }

    final contestSubs = subs
        .where((s) =>
            s['contestId'] == contestId &&
            s['author']?['participantType'] == 'CONTESTANT')
        .toList();

    Map<String, Map<String, dynamic>> problems = {};
    for (var s in contestSubs) {
      String idx = s['problem']['index'] ?? "?";
      String name = s['problem']['name'] ?? "Unknown";

      if (!problems.containsKey(idx)) {
        problems[idx] = {
          "index": idx,
          "name": name,
          "solved": false,
          "tryCount": 0,
          "lastVerdict": null,
        };
      }

      problems[idx]!["tryCount"] = (problems[idx]!["tryCount"] as int) + 1;

      if (s['verdict'] == 'OK') {
        problems[idx]!["solved"] = true;
        problems[idx]!["lastVerdict"] = "OK";
      } else if (problems[idx]!["solved"] != true && s['verdict'] != null) {
        problems[idx]!["lastVerdict"] = s['verdict'];
      }
    }

    List<Map<String, dynamic>> problemList = problems.values.toList();
    problemList
        .sort((a, b) => (a['index'] as String).compareTo(b['index'] as String));

    Map<String, int> contestMistakes = {};
    for (var s in contestSubs.where((s) => s['verdict'] != 'OK')) {
      final verdict = (s['verdict'] ?? 'UNKNOWN').toString();
      contestMistakes[verdict] = (contestMistakes[verdict] ?? 0) + 1;
    }

    Map<String, String> summaryData = {};
    if (ratingData != null) {
      summaryData["Rank"] = "${ratingData['rank']}";
      summaryData["Old Rating"] = "${ratingData['oldRating']}";
      summaryData["New Rating"] = "${ratingData['newRating']}";
      int delta =
          (ratingData['newRating'] as int) - (ratingData['oldRating'] as int);
      summaryData["Delta"] = delta >= 0 ? "+$delta" : "$delta";
    } else {
      summaryData["Rank"] = "N/A";
      summaryData["Old Rating"] = "-";
      summaryData["New Rating"] = "-";
      summaryData["Delta"] = "-";
    }
    summaryData["Solved"] =
        "${problemList.where((p) => p['solved'] == true).length}";
    summaryData["Total Submissions"] = "${contestSubs.length}";

    return [
      {
        "title": "Performance Summary",
        "type": "stat_grid",
        "data": summaryData,
      },
      {
        "title": "Problem Analysis",
        "type": "detailed_problem_list",
        "data": problemList,
      },
      {
        "title": "Verdict Distribution",
        "type": "pie_chart",
        "data": contestMistakes,
      },
    ];
  }

  static Future<Map<String, dynamic>> generateContestAnalysis(
    String handle,
    int contestId, {
    List<dynamic>? submissions,
    List<dynamic>? ratingHistory,
  }) async {
    final subs = submissions ?? await fetchSubmissions(handle);
    final history = ratingHistory ?? await fetchRatingHistory(handle);

    final contestSubs = subs
        .where((s) =>
            s['contestId'] == contestId &&
            s['author']?['participantType'] == 'CONTESTANT')
        .toList();

    contestSubs.sort(
        (a, b) => a['creationTimeSeconds'].compareTo(b['creationTimeSeconds']));

    Map<String, dynamic>? solvedFirst;
    for (var s in contestSubs) {
      if (s['verdict'] == 'OK') {
        final rel = (s['relativeTimeSeconds'] as num?)?.toInt() ?? 0;
        solvedFirst = {
          "problem": s['problem']['index'],
          "name": s['problem']['name'],
          "minutes": (rel / 60).round(),
        };
        break;
      }
    }

    final Map<String, int> failedDifficulty = {};
    final Map<String, int> mistakes = {};

    for (var s in contestSubs) {
      if (s['verdict'] != 'OK') {
        final rating = s['problem']['rating'];
        if (rating != null) {
          final key = rating.toString();
          failedDifficulty[key] = (failedDifficulty[key] ?? 0) + 1;
        }
        final verdict = (s['verdict'] ?? 'UNKNOWN').toString();
        mistakes[verdict] = (mistakes[verdict] ?? 0) + 1;
      }
    }

    final contestRating = history.firstWhere(
      (c) => c['contestId'] == contestId,
      orElse: () => null,
    );

    Map<String, dynamic>? contestInfo;
    if (contestRating != null) {
      contestInfo = {
        "rank": contestRating['rank'],
        "rating_change":
            contestRating['newRating'] - contestRating['oldRating'],
        "new_rating": contestRating['newRating'],
      };
    }

    return {
      "contest_id": contestId,
      "solved_first": solvedFirst,
      "failed_difficulties": failedDifficulty,
      "mistakes": mistakes,
      "contest_info": contestInfo,
    };
  }

  // ===========================================================================
  // CACHE & SYNC HELPERS
  // ===========================================================================

  static Future<bool> resyncAllData({String? handle}) async {
    _cachedProblemSet = null;
    _mentorProfileCache.clear();
    CfRepository.invalidate();
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove('cached_problem_set');
    await prefs.remove('last_problem_fetch_time');
    await prefs.remove('last_saved_contest_id');

    final tasks = <Future<dynamic>>[
      fetchProblemSet(forceRefresh: true),
    ];
    final targetHandle = handle ?? prefs.getString('handle');
    if (targetHandle != null && targetHandle.isNotEmpty) {
      tasks.add(CfRepository.load(targetHandle, forceRefresh: true));
    }
    final results = await Future.wait(tasks);
    final fresh = results[0] as Map<String, dynamic>;
    return fresh.isNotEmpty;
  }

  static Future<void> clearCache() async {
    _cachedProblemSet = null;
    _mentorProfileCache.clear();
    CfRepository.invalidate();
    final prefs = await SharedPreferences.getInstance();

    final keys = prefs.getKeys();
    for (final k in keys) {
      if (k.contains('cached') ||
          k.contains('problem') ||
          k.contains('contest')) {
        await prefs.remove(k);
      }
    }
  }

  static Future<Map<String, dynamic>> changeHandle(String newHandle) async {
    final res = await saveHandle(newHandle);
    if (res['ok'] == true) {
      _mentorProfileCache.clear();
    }
    return res;
  }
}
