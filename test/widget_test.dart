import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:codeforces_tool_app/api_service.dart';
import 'package:codeforces_tool_app/dashboard/rating_predictor_widget.dart';
import 'package:codeforces_tool_app/login_page.dart';
import 'package:codeforces_tool_app/problem_details_page.dart';
import 'package:codeforces_tool_app/register_page.dart';
import 'package:codeforces_tool_app/services/cf_repository.dart';
import 'package:codeforces_tool_app/services/smooth_text_streamer.dart';

void main() {
  test('analyzeLifetimePerformance handles empty list without NaN', () {
    final result = ApiService.analyzeLifetimePerformance([]);
    expect(result['total_submissions'], 0);
    expect(result['total_solved'], 0);
    expect(result['accuracy'], '0.0');
    expect(result['hardest_solved'], 0);
    expect(result['top_weak_tags'], isEmpty);
  });

  test('Topic Mastery does NOT give 100% or Expert for solving 1 easy problem',
      () {
    final subs = [
      // 1 easy 800-rated DP problem solved on first try (duplicated AC too!)
      {
        'verdict': 'OK',
        'creationTimeSeconds': 1700000000,
        'problem': {
          'contestId': 1900,
          'index': 'A',
          'name': 'Easy DP',
          'rating': 800,
          'tags': ['dp'],
        },
      },
      {
        'verdict': 'OK',
        'creationTimeSeconds': 1700000100,
        'problem': {
          'contestId': 1900,
          'index': 'A',
          'name': 'Easy DP',
          'rating': 800,
          'tags': ['dp'],
        },
      },
      // 25 solid 1700-rated greedy problems solved
      for (int i = 0; i < 25; i++)
        {
          'verdict': 'OK',
          'creationTimeSeconds': 1700010000 + i * 1000,
          'problem': {
            'contestId': 1800 + i,
            'index': 'C',
            'name': 'Greedy $i',
            'rating': 1700,
            'tags': ['greedy'],
          },
        },
    ];

    final topics = CfRepository.computeTopicMastery(subs, userRating: 1600);
    final dp = topics.firstWhere((t) => t.tag == 'dp');
    final greedy = topics.firstWhere((t) => t.tag == 'greedy');

    // Duplicate AC deduplicated to 1 unique solved
    expect(dp.uniqueSolved, 1);
    expect(dp.uniqueAttempted, 1);
    // 1 solved problem is Unproven and nowhere near 100%
    expect(dp.masteryLevel, 'Unproven');
    expect(dp.masteryScore, lessThan(15.0));

    // 25 solved at 1700 rating earns a genuinely high mastery score
    expect(greedy.uniqueSolved, 25);
    expect(greedy.masteryScore, greaterThan(55.0));
    expect(greedy.masteryScore, greaterThan(dp.masteryScore * 4));
  });

  test('buildProfileData counts tagless solved problems and deduplicates rating buckets',
      () {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final subs = [
      {
        'verdict': 'OK',
        'creationTimeSeconds': nowSec,
        'author': {'participantType': 'PRACTICE'},
        'problem': {
          'contestId': 2000,
          'index': 'A',
          'name': 'Tagless Problem',
          'rating': 1000,
          'tags': [],
        },
      },
      {
        'verdict': 'OK',
        'creationTimeSeconds': nowSec - 60,
        'author': {'participantType': 'PRACTICE'},
        'problem': {
          'contestId': 2000,
          'index': 'A',
          'name': 'Tagless Problem',
          'rating': 1000,
          'tags': [],
        },
      },
    ];

    final profile = CfRepository.buildProfileData(
      handle: 'tester',
      userInfo: {'handle': 'tester', 'rating': 1400},
      submissions: subs,
      ratingHistory: [],
    );

    expect(profile.uniqueSolvedCount, 1);
    expect(profile.ratingDistribution[1000], 1);
    expect(profile.currentStreak, 1);
  });

  test('computeContestDebrief separates CONTESTANT live solves from PRACTICE upsolves',
      () {
    final contestProblems = [
      {'index': 'A', 'name': 'Alpha', 'rating': 800, 'tags': ['math']},
      {'index': 'B', 'name': 'Beta', 'rating': 1200, 'tags': ['greedy']},
      {'index': 'C', 'name': 'Gamma', 'rating': 1500, 'tags': ['dp']},
    ];
    final subs = [
      // Live WA then AC on A
      {
        'contestId': 1950,
        'verdict': 'WRONG_ANSWER',
        'passedTestCount': 2,
        'creationTimeSeconds': 100,
        'relativeTimeSeconds': 300,
        'author': {'participantType': 'CONTESTANT'},
        'problem': contestProblems[0],
      },
      {
        'contestId': 1950,
        'verdict': 'OK',
        'creationTimeSeconds': 200,
        'relativeTimeSeconds': 600,
        'author': {'participantType': 'CONTESTANT'},
        'problem': contestProblems[0],
      },
      // Live WA on B (unsolved live, NOT upsolved)
      {
        'contestId': 1950,
        'verdict': 'WRONG_ANSWER',
        'passedTestCount': 6,
        'creationTimeSeconds': 300,
        'relativeTimeSeconds': 2400,
        'author': {'participantType': 'CONTESTANT'},
        'problem': contestProblems[1],
      },
      // Practice upsolve on C with INT_MAX relativeTimeSeconds
      {
        'contestId': 1950,
        'verdict': 'OK',
        'creationTimeSeconds': 999999,
        'relativeTimeSeconds': 2147483647,
        'author': {'participantType': 'PRACTICE'},
        'problem': contestProblems[2],
      },
    ];

    final debrief = CfRepository.computeContestDebrief(
      contestId: 1950,
      contestName: 'Codeforces Round 950 (Div. 3)',
      submissions: subs,
      ratingHistory: [
        {
          'contestId': 1950,
          'rank': 1200,
          'oldRating': 1300,
          'newRating': 1345,
        }
      ],
      contestProblems: contestProblems,
      durationSeconds: 7200,
    );

    expect(debrief.liveSolvedCount, 1);
    expect(debrief.upsolvedCount, 1);
    expect(debrief.totalWrongOnSolved, 1);
    expect(debrief.firstSolveMinutes, 10);
    // Practice AC on C must NOT pollute live solves; B should be recommended upsolve!
    expect(debrief.recommendedUpsolve?.index, 'B');
    expect(debrief.recommendedUpsolve?.failedOnTest, 7);
    expect(debrief.delta, 45);
  });

  testWidgets('LoginPage validates empty fields before calling server',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.tap(find.text('LOGIN'));
    await tester.pump();
    expect(find.text('Please enter both email and password'), findsOneWidget);
  });

  testWidgets('RegisterPage validates email format and password length',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterPage()));

    await tester.enterText(find.byType(TextField).at(0), 'invalid-email');
    await tester.enterText(find.byType(TextField).at(1), 'password123');
    await tester.tap(find.text('REGISTER'));
    await tester.pump();
    expect(find.text('Please enter a valid email address'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
    await tester.enterText(find.byType(TextField).at(1), '123');
    await tester.tap(find.text('REGISTER'));
    await tester.pumpAndSettle();
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
  });

  testWidgets('RatingPredictorWidget rejects Contest Mode without Contest ID',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RatingPredictorWidget(handle: 'tourist'),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Quick Mode'));
    await tester.pump();
    expect(find.text('Contest Mode'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), '1500');
    await tester.enterText(find.byType(TextField).at(2), '500');
    await tester.tap(find.text('Predict Delta'));
    await tester.pump();

    expect(
        find.text('Enter a valid Contest ID for Contest Mode'), findsOneWidget);
  });

  testWidgets('ProblemDetailsPage renders separate Statement and Editorial buttons',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProblemDetailsPage(
          problem: {
            'contestId': 1900,
            'index': 'A',
            'name': 'Cover in Water',
            'rating': 800,
            'tags': ['greedy', 'implementation'],
          },
        ),
      ),
    );

    expect(find.text('Cover in Water'), findsOneWidget);
    expect(find.text('Read Statement on Codeforces'), findsOneWidget);
    expect(find.text('Find Editorial'), findsOneWidget);
    expect(find.text('Ask AI for Hints'), findsOneWidget);
  });

  test('SmoothTextStreamer reveals streamed chunks incrementally and completes',
      () async {
    final updates = <String>[];
    final completer = Completer<String>();
    final controller = StreamController<String>();

    final streamer = SmoothTextStreamer(
      onUpdate: updates.add,
      onDone: completer.complete,
    )..start(controller.stream);

    controller.add('Hello ');
    controller.add('CP Mentor!');
    await controller.close();

    final finalText = await completer.future.timeout(const Duration(seconds: 3));
    streamer.dispose();

    expect(finalText, 'Hello CP Mentor!');
    expect(updates.length, greaterThan(3));
    expect(updates.last, 'Hello CP Mentor!');
  });
}
