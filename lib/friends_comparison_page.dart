import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'services/cf_repository.dart';
import 'settings/settings_page.dart';
import 'theme/app_theme.dart';

class FriendsComparisonPage extends StatefulWidget {
  final String handle;
  final String email;

  const FriendsComparisonPage({
    super.key,
    required this.handle,
    required this.email,
  });

  @override
  State<FriendsComparisonPage> createState() => _FriendsComparisonPageState();
}

class _FriendsComparisonPageState extends State<FriendsComparisonPage> {
  final TextEditingController _friendController = TextEditingController();
  List<String> friends = [];
  Map<String, Map<String, dynamic>> usersByLower = {};
  bool loading = true;
  bool adding = false;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _friendController.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('friends') ?? [];
    // Deduplicate case-insensitively and exclude self
    final seen = <String>{widget.handle.trim().toLowerCase()};
    final cleaned = <String>[];
    for (final f in saved) {
      final lower = f.trim().toLowerCase();
      if (lower.isNotEmpty && seen.add(lower)) {
        cleaned.add(f.trim());
      }
    }
    if (mounted) setState(() => friends = cleaned);
    await _fetchAllBatched();
  }

  Future<void> _saveFriends() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('friends', friends);
  }

  Future<void> _fetchAllBatched() async {
    if (mounted) setState(() => loading = true);
    final allHandles = [widget.handle, ...friends];
    final map = await ApiService.fetchUsersBatch(allHandles);
    if (!mounted) return;
    setState(() {
      usersByLower = map;
      loading = false;
    });
  }

  Future<void> _addFriend() async {
    final entered = _friendController.text.trim();
    if (entered.isEmpty || adding) return;

    final lower = entered.toLowerCase();
    if (lower == widget.handle.trim().toLowerCase()) {
      _snack("You are already on the leaderboard.", AppTheme.warning);
      return;
    }
    if (friends.any((f) => f.toLowerCase() == lower)) {
      _snack("$entered is already in your friends list.", AppTheme.warning);
      return;
    }

    setState(() => adding = true);
    final user = await ApiService.fetchCodeforcesUser(entered);
    if (!mounted) return;
    setState(() => adding = false);

    if (user == null) {
      _snack("Codeforces handle '$entered' not found.", AppTheme.danger);
      return;
    }

    final canonical = (user['handle'] as String?) ?? entered;
    setState(() {
      friends.add(canonical);
      usersByLower[canonical.toLowerCase()] = user;
    });
    _friendController.clear();
    await _saveFriends();
    _snack("Added $canonical to leaderboard!", AppTheme.success);
  }

  Future<void> _removeFriend(String friend) async {
    setState(() {
      friends.removeWhere((f) => f.toLowerCase() == friend.toLowerCase());
      usersByLower.remove(friend.toLowerCase());
    });
    await _saveFriends();
  }

  void _snack(String msg, Color bg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: bg));
  }

  void _openHeadToHead(String friendHandle) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _HeadToHeadSheet(
        myHandle: widget.handle,
        friendHandle: friendHandle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myInfo = usersByLower[widget.handle.trim().toLowerCase()];
    final myRating = (myInfo?['rating'] as num?)?.toInt();

    // Build unified ranked leaderboard INCLUDING "You"
    final entries = <Map<String, dynamic>>[
      {
        'handle': (myInfo?['handle'] as String?) ?? widget.handle,
        'isMe': true,
        'info': myInfo,
        'rating': myRating,
        'maxRating': (myInfo?['maxRating'] as num?)?.toInt(),
      },
      ...friends.map((f) {
        final info = usersByLower[f.toLowerCase()];
        return {
          'handle': (info?['handle'] as String?) ?? f,
          'isMe': false,
          'info': info,
          'rating': (info?['rating'] as num?)?.toInt(),
          'maxRating': (info?['maxRating'] as num?)?.toInt(),
        };
      }),
    ];

    entries.sort((a, b) {
      final ra = (a['rating'] as int?) ?? -1;
      final rb = (b['rating'] as int?) ?? -1;
      return rb.compareTo(ra);
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text("Friends Leaderboard"),
        actions: [
          IconButton(
            tooltip: "Refresh",
            icon: const Icon(Icons.refresh_rounded, size: 22),
            onPressed: _fetchAllBatched,
          ),
          IconButton(
            tooltip: "Settings",
            icon: const Icon(Icons.settings_outlined, size: 22),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SettingsPage(email: widget.email, handle: widget.handle),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _friendController,
                    onSubmitted: (_) => _addFriend(),
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 15.5),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.person_add_alt_1_rounded,
                          color: AppTheme.textSecondary, size: 22),
                      hintText: "Add handle (e.g. tourist)",
                      hintStyle: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 14.5),
                      filled: true,
                      fillColor: AppTheme.surface,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 15),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.accent),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 54,
                  child: ElevatedButton(
                    onPressed: adding ? null : _addFriend,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: adding
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Text("Add",
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: loading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppTheme.accent))
                  : RefreshIndicator(
                      color: AppTheme.accent,
                      backgroundColor: AppTheme.surface,
                      onRefresh: _fetchAllBatched,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 100),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final e = entries[index];
                          final handle = e['handle'] as String;
                          final isMe = e['isMe'] == true;
                          final rating = e['rating'] as int?;
                          final maxRating = e['maxRating'] as int?;
                          final info = e['info'] as Map<String, dynamic>?;
                          final rankPos = index + 1;
                          final rankColor = rankPos == 1
                              ? AppTheme.accentSoft
                              : AppTheme.textSecondary;

                          final diffFromMe =
                              (!isMe && rating != null && myRating != null)
                                  ? rating - myRating
                                  : null;

                          return AppCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            borderColor: isMe
                                ? AppTheme.accent.withValues(alpha: 0.55)
                                : null,
                            onTap: isMe ? null : () => _openHeadToHead(handle),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 34,
                                  child: Text(
                                    "#$rankPos",
                                    style: AppTheme.mono(
                                      color: rankColor,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              isMe ? "$handle (You)" : handle,
                                              style: TextStyle(
                                                color: isMe
                                                    ? AppTheme.accentSoft
                                                    : AppTheme.textPrimary,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 17,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (diffFromMe != null) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              "${diffFromMe >= 0 ? '+' : ''}$diffFromMe vs you",
                                              style: AppTheme.mono(
                                                color: diffFromMe >= 0
                                                    ? AppTheme.danger
                                                    : AppTheme.success,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        info == null
                                            ? "Offline"
                                            : (rating == null
                                                ? "Unrated"
                                                : "${AppTheme.shortRank(rating)}${maxRating != null ? ' · Peak $maxRating' : ''}"),
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                RatingBadge(rating: rating, fontSize: 13.5),
                                if (!isMe) ...[
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: "Remove friend",
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppTheme.textMuted,
                                    ),
                                    onPressed: () => _removeFriend(handle),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeadToHeadSheet extends StatefulWidget {
  final String myHandle;
  final String friendHandle;

  const _HeadToHeadSheet({
    required this.myHandle,
    required this.friendHandle,
  });

  @override
  State<_HeadToHeadSheet> createState() => _HeadToHeadSheetState();
}

class _HeadToHeadSheetState extends State<_HeadToHeadSheet> {
  bool loading = true;
  CfProfileData? me;
  CfProfileData? friend;

  @override
  void initState() {
    super.initState();
    _loadBoth();
  }

  Future<void> _loadBoth() async {
    try {
      final res = await Future.wait([
        CfRepository.load(widget.myHandle),
        CfRepository.load(widget.friendHandle),
      ]);
      if (!mounted) return;
      setState(() {
        me = res[0];
        friend = res[1];
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: loading
            ? const SizedBox(
                height: 220,
                child: Center(
                  child: CircularProgressIndicator(color: AppTheme.accent),
                ),
              )
            : (me == null || friend == null)
                ? const SizedBox(
                    height: 160,
                    child: Center(
                      child: Text("Could not load head-to-head comparison.",
                          style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppTheme.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              me!.handle,
                              style: const TextStyle(
                                color: AppTheme.accentSoft,
                                fontWeight: FontWeight.w800,
                                fontSize: 19,
                              ),
                            ),
                          ),
                          const Text("VS",
                              style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5)),
                          Expanded(
                            child: Text(
                              friend!.handle,
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 19,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _compareRow(
                        "Current Rating",
                        "${me!.rating ?? 'Unrated'}",
                        "${friend!.rating ?? 'Unrated'}",
                        (me!.rating ?? 0) >= (friend!.rating ?? 0),
                      ),
                      _compareRow(
                        "Peak Rating",
                        "${me!.maxRating ?? '—'}",
                        "${friend!.maxRating ?? '—'}",
                        (me!.maxRating ?? 0) >= (friend!.maxRating ?? 0),
                      ),
                      _compareRow(
                        "Unique Solved",
                        "${me!.uniqueSolvedCount}",
                        "${friend!.uniqueSolvedCount}",
                        me!.uniqueSolvedCount >= friend!.uniqueSolvedCount,
                      ),
                      _compareRow(
                        "Rated Contests",
                        "${me!.ratingHistory.length}",
                        "${friend!.ratingHistory.length}",
                        me!.ratingHistory.length >=
                            friend!.ratingHistory.length,
                      ),
                      _compareRow(
                        "Current Streak",
                        "${me!.currentStreak}d",
                        "${friend!.currentStreak}d",
                        me!.currentStreak >= friend!.currentStreak,
                      ),
                      const SizedBox(height: 12),
                      Builder(builder: (_) {
                        final common = me!.solvedIds
                            .intersection(friend!.solvedIds)
                            .length;
                        final onlyFriend = friend!.solvedIds
                            .difference(me!.solvedIds)
                            .length;
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.bg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  Text("$common",
                                      style: AppTheme.mono(
                                          color: AppTheme.cyan, fontSize: 18)),
                                  const SizedBox(height: 2),
                                  const Text("Common",
                                      style: TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 13)),
                                ],
                              ),
                              Column(
                                children: [
                                  Text("$onlyFriend",
                                      style: AppTheme.mono(
                                          color: AppTheme.accentSoft,
                                          fontSize: 18)),
                                  const SizedBox(height: 2),
                                  Text("Only ${friend!.handle}",
                                      style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 13)),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
      ),
    );
  }

  Widget _compareRow(
      String label, String leftVal, String rightVal, bool leftWins) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              leftVal,
              style: AppTheme.mono(
                color: leftWins ? AppTheme.success : AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              rightVal,
              textAlign: TextAlign.end,
              style: AppTheme.mono(
                color: !leftWins ? AppTheme.success : AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
