import json
import os
import threading
import time
from dataclasses import dataclass

import numpy as np
import requests
from numpy.fft import fft, ifft


# ── Helpers ──────────────────────────────────────────────────────────────────

def intdiv(x: int, y: int) -> int:
    return -(-x // y) if x < 0 else x // y


# ── Data Classes ─────────────────────────────────────────────────────────────

@dataclass
class Contestant:
    party: str
    points: float
    penalty: int
    rating: int
    need_rating: int = 0
    delta: int = 0
    performance: int = 0
    rank: float = 0.0
    seed: float = 0.0


# ── Mike Mirzayanov + Carrot FFT Rating & Performance Calculator ─────────────

class CodeforcesRatingCalculator:
    """Faithful O(N log N) FFT implementation of Mike Mirzayanov's rating
    algorithm plus Carrot/ffao's binary-search Performance Rating."""

    MIN_RATING = -500
    MAX_RATING = 6000

    def __init__(self, standings: list[tuple[str, float, int, int]]) -> None:
        self.contestants = [
            Contestant(handle, points, penalty, rating if rating > 0 else 1400)
            for handle, points, penalty, rating in standings
        ]
        self.adjustment: int = 0
        self._precalc_seed()
        self._reassign_ranks()
        self._process()
        self._update_delta()

    def calculate_rating_changes(self) -> dict[str, int]:
        return {c.party: c.delta for c in self.contestants}

    def get_seed(self, rating: int, me: Contestant | None = None) -> float:
        r_idx = max(0, min(2 * self._max - 1, rating + self._offset))
        seed = float(self.seed[r_idx].real)
        if me is not None:
            diff = (rating + self._offset) - (me.rating + self._offset)
            if diff < 0:
                diff += len(self.elo_win_prob)
            seed -= float(self.elo_win_prob[diff])
        return seed

    def _precalc_seed(self) -> None:
        MAX = 8192
        self._max = MAX
        self._offset = 1000  # Supports ratings down to -1000 cleanly
        self.elo_win_prob = np.roll(
            1.0 / (1.0 + np.power(10.0, np.arange(-MAX, MAX) / 400.0)), -MAX
        )
        count = np.zeros(2 * MAX)
        for a in self.contestants:
            r = max(0, min(2 * MAX - 1, a.rating + self._offset))
            count[r] += 1
        self.seed = 1.0 + ifft(fft(count) * fft(self.elo_win_prob)).real

    def _reassign_ranks(self) -> None:
        contestants = self.contestants
        contestants.sort(key=lambda o: (-o.points, o.penalty))
        points = penalty = None
        rank = 0.0
        for i in reversed(range(len(contestants))):
            if contestants[i].points != points or contestants[i].penalty != penalty:
                rank = float(i + 1)
                points = contestants[i].points
                penalty = contestants[i].penalty
            contestants[i].rank = rank

    def _calc_raw_delta(self, contestant: Contestant, assumed_rating: int) -> int:
        seed = self.get_seed(assumed_rating, contestant)
        mid_rank = (contestant.rank * seed) ** 0.5
        need_rating = self._rank_to_rating(mid_rank, contestant)
        return intdiv(need_rating - assumed_rating, 2)

    def _process(self) -> None:
        for a in self.contestants:
            a.seed = self.get_seed(a.rating, a)
            mid_rank = (a.rank * a.seed) ** 0.5
            a.need_rating = self._rank_to_rating(mid_rank, a)
            a.delta = intdiv(a.need_rating - a.rating, 2)

    def _rank_to_rating(self, rank: float, me: Contestant) -> int:
        left, right = self.MIN_RATING, self.MAX_RATING
        while right - left > 1:
            mid = (left + right) // 2
            if self.get_seed(mid, me) < rank:
                right = mid
            else:
                left = mid
        return left

    def _update_delta(self) -> None:
        contestants = self.contestants
        n = len(contestants)
        if n == 0:
            return
        contestants.sort(key=lambda o: -o.rating)
        correction1 = intdiv(-sum(c.delta for c in contestants), n) - 1
        for c in contestants:
            c.delta += correction1
        zero_sum_count = min(int(4 * round(n ** 0.5 + 1e-9)), n)
        delta_sum = -sum(contestants[i].delta for i in range(zero_sum_count))
        correction2 = min(0, max(-10, intdiv(delta_sum, zero_sum_count)))
        for c in contestants:
            c.delta += correction2
        self.adjustment = correction1 + correction2

    def calc_performance(self, contestant: Contestant) -> int:
        """Exact Carrot/ffao performance rating: rating where delta + adjustment == 0."""
        if contestant.rank <= 1.0:
            max_pool = max((c.rating for c in self.contestants), default=2400)
            return min(4500, max_pool + 400)

        left, right = self.MIN_RATING, self.MAX_RATING
        while left < right:
            mid = (left + right) // 2
            if self._calc_raw_delta(contestant, mid) + self.adjustment <= 0:
                right = mid
            else:
                left = mid + 1
        return left


# ── Caches ────────────────────────────────────────────────────────────────────

CACHE_FILE = os.path.join(os.path.dirname(__file__), "distributions_cache.json")
CACHE_TTL_SECONDS = 60 * 60 * 6  # 6 hours for contest lists
_CACHE_LOCK = threading.Lock()

# In-memory short-TTL cache for live/specific contest standings (5 minutes)
_STANDINGS_CACHE: dict[int, tuple[float, dict]] = {}
_STANDINGS_TTL_SECONDS = 300


def _load_cache() -> dict:
    with _CACHE_LOCK:
        if os.path.exists(CACHE_FILE):
            try:
                with open(CACHE_FILE, "r") as f:
                    return json.load(f)
            except Exception:
                pass
        return {}


def _save_cache(cache: dict) -> None:
    with _CACHE_LOCK:
        try:
            tmp_path = CACHE_FILE + ".tmp"
            with open(tmp_path, "w") as f:
                json.dump(cache, f)
            os.replace(tmp_path, CACHE_FILE)
        except Exception:
            pass


def _cf_get(url: str, params: dict | None = None, timeout: int = 15) -> dict | None:
    """Rate-limit-resilient Codeforces API GET helper."""
    for attempt in range(2):
        try:
            resp = requests.get(url, params=params, timeout=timeout)
            if resp.status_code in (429, 503):
                time.sleep(1.5 * (attempt + 1))
                continue
            if resp.status_code != 200:
                return None
            data = resp.json()
            if data.get("status") == "OK":
                return data
            comment = str(data.get("comment", ""))
            if "Call limit exceeded" in comment:
                time.sleep(1.5 * (attempt + 1))
                continue
            return None
        except Exception:
            if attempt == 0:
                time.sleep(0.5)
    return None


# ── Division Config ───────────────────────────────────────────────────────────

CONTEST_FETCH_LIMIT: dict[str, int] = {
    "Div 1": 8,
    "Div 2": 5,
    "Div 3": 5,
    "Div 4": 5,
    "Edu": 6,
}

POOL_SIZE_BOUNDS: dict[str, tuple[int, int]] = {
    "Div 1": (200, 5_000),
    "Div 2": (4_000, 35_000),
    "Div 3": (3_000, 30_000),
    "Div 4": (3_000, 35_000),
    "Edu": (2_000, 25_000),
}


def _normalise_ctype(ctype: str) -> str:
    ct = ctype.upper().replace(".", "").replace(" ", "")
    if "DIV1" in ct:
        return "Div 1"
    if "DIV3" in ct:
        return "Div 3"
    if "DIV4" in ct:
        return "Div 4"
    if "EDU" in ct:
        return "Edu"
    return "Div 2"


def _ctype_to_search(ctype_norm: str) -> tuple[str, list[str]]:
    return {
        "Div 1": ("Div. 1", ["Div. 2", "Div. 3", "+"]),
        "Div 2": ("Div. 2", ["Div. 1"]),
        "Div 3": ("Div. 3", []),
        "Div 4": ("Div. 4", []),
        "Edu": ("Educational", []),
    }[ctype_norm]


# ── CF API Helpers ────────────────────────────────────────────────────────────

def _fetch_recent_contest_ids(ctype_norm: str) -> list[int]:
    limit = CONTEST_FETCH_LIMIT[ctype_norm]
    cache = _load_cache()
    list_key = f"contest_list_{ctype_norm}_{limit}"

    entry = cache.get(list_key)
    if isinstance(entry, dict):
        if time.time() - entry.get("ts", 0) < CACHE_TTL_SECONDS:
            return entry["ids"]

    data = _cf_get("https://codeforces.com/api/contest.list", timeout=10)
    if not data:
        return []

    search_str, excludes = _ctype_to_search(ctype_norm)
    valid_ids: list[int] = []

    for c in data["result"]:
        name = c.get("name", "")
        if c.get("phase") != "FINISHED":
            continue
        if search_str not in name:
            continue
        if any(ex in name for ex in excludes):
            continue
        valid_ids.append(c["id"])
        if len(valid_ids) >= limit:
            break

    if valid_ids:
        cache[list_key] = {"ids": valid_ids, "ts": time.time()}
        _save_cache(cache)

    return valid_ids


def get_registered_ratings(contest_id: int) -> list[tuple[int, int]]:
    """
    Returns list of (rank, old_effective_rating) for rated participants in a past contest.
    Uses `oldRating` (or 1400 for first-timers where oldRating == 0) to match
    Codeforces' true pre-contest ELO pool without post-contest winner bias or
    first-timer -500 display distortion.
    """
    cache = _load_cache()
    contest_key = f"contest_v2_{contest_id}"
    if contest_key in cache:
        return [(r[0], r[1]) for r in cache[contest_key]]

    data = _cf_get(
        "https://codeforces.com/api/contest.ratingChanges",
        params={"contestId": contest_id},
        timeout=15,
    )
    if not data:
        return []

    results: list[tuple[int, int]] = []
    for row in data["result"]:
        old = int(row.get("oldRating", 0) or 0)
        rating = old if old > 0 else 1400
        results.append((int(row["rank"]), rating))

    if results:
        cache[contest_key] = results
        _save_cache(cache)

    return results


# ── Core Prediction Logic ─────────────────────────────────────────────────────

def _run_single_prediction(
    standings_data: list[tuple[int, int]],
    my_rating: int,
    expected_rank: int,
) -> tuple[int, int] | None:
    """Returns (delta, performance) for inserting user at expected_rank."""
    if not standings_data:
        return None

    sorted_data = sorted(standings_data, key=lambda x: x[0])
    ratings_in_order = [r for (_, r) in sorted_data]
    n = len(ratings_in_order)

    rank_to_use = max(1, min(expected_rank, n + 1))
    insert_pos = rank_to_use - 1
    ratings_in_order.insert(insert_pos, my_rating if my_rating > 0 else 1400)

    standings = [
        (
            "_ME_" if i == insert_pos else f"u{i}",
            float(-i),
            0,
            rating,
        )
        for i, rating in enumerate(ratings_in_order)
    ]

    calc = CodeforcesRatingCalculator(standings)
    for c in calc.contestants:
        if c.party == "_ME_":
            perf = calc.calc_performance(c)
            return c.delta, perf

    return None


def _pool_size_ok(n: int, ctype_norm: str) -> bool:
    lo, hi = POOL_SIZE_BOUNDS[ctype_norm]
    return lo <= n <= hi


# ── Public API: Quick Mode (Averaged Recent Division Contests) ────────────────

def predict_from_latest_contest(
    my_rating: int, expected_rank: int, ctype: str
) -> dict:
    ctype_norm = _normalise_ctype(ctype)
    cids = _fetch_recent_contest_ids(ctype_norm)
    er = my_rating if my_rating > 0 else 1400

    if not cids:
        raise RuntimeError(f"Could not fetch recent Codeforces contests for {ctype_norm}")

    deltas: list[int] = []
    perfs: list[int] = []
    pools: list[int] = []

    for idx, cid in enumerate(cids):
        cache = _load_cache()
        was_cached = f"contest_v2_{cid}" in cache
        standings_data = get_registered_ratings(cid)
        if not was_cached and idx < len(cids) - 1:
            time.sleep(0.4)  # Respect Codeforces API rate limits

        if not standings_data:
            continue

        n = len(standings_data)
        if not _pool_size_ok(n, ctype_norm):
            continue

        res = _run_single_prediction(standings_data, er, expected_rank)
        if res is not None:
            d, p = res
            deltas.append(d)
            perfs.append(p)
            pools.append(n)

    if not deltas:
        raise RuntimeError("No valid recent contests available for prediction right now.")

    avg_delta = round(sum(deltas) / len(deltas))
    avg_perf = round(sum(perfs) / len(perfs))
    min_d = min(deltas)
    max_d = max(deltas)
    margin = max(abs(avg_delta - min_d), abs(max_d - avg_delta))

    return {
        "delta": avg_delta,
        "performance": avg_perf,
        "newRating": er + avg_delta,
        "minDelta": min_d,
        "maxDelta": max_d,
        "margin": margin,
        "samplesUsed": len(deltas),
        "avgPoolSize": round(sum(pools) / len(pools)),
        "exact": False,
    }


# ── Public API: Exact Contest Mode (FFT + Full Points & Penalty) ──────────────

def _fetch_contest_standings_bundle(contest_id: int) -> dict:
    now = time.time()
    cached = _STANDINGS_CACHE.get(contest_id)
    if cached and (now - cached[0]) < _STANDINGS_TTL_SECONDS:
        return cached[1]

    standings_resp = _cf_get(
        "https://codeforces.com/api/contest.standings",
        params={
            "contestId": contest_id,
            "from": 1,
            "count": 100000,
            "showUnofficial": "false",
        },
        timeout=25,
    )
    if not standings_resp:
        raise RuntimeError(f"Could not fetch standings for contest {contest_id}.")

    contest_info = standings_resp["result"].get("contest", {})
    rows = standings_resp["result"].get("rows", [])
    if not rows:
        raise RuntimeError(f"Contest {contest_id} has no official standings yet.")

    # Prefer exact oldRating from contest.ratingChanges if already finalized
    ratings_by_handle: dict[str, int] = {}
    rc_resp = _cf_get(
        "https://codeforces.com/api/contest.ratingChanges",
        params={"contestId": contest_id},
        timeout=20,
    )
    if rc_resp and rc_resp.get("result"):
        for item in rc_resp["result"]:
            h = item.get("handle")
            old_r = int(item.get("oldRating", 0) or 0)
            if h:
                ratings_by_handle[h.lower()] = old_r if old_r > 0 else 1400
    else:
        # Live/unfinalized contest: fetch in larger batches with gentle pacing
        handles = []
        for row in rows:
            members = row.get("party", {}).get("members") or []
            if members and members[0].get("handle"):
                handles.append(members[0]["handle"])

        batch_size = 500
        for i in range(0, min(len(handles), 25000), batch_size):
            batch = handles[i : i + batch_size]
            info = _cf_get(
                "https://codeforces.com/api/user.info",
                params={"handles": ";".join(batch)},
                timeout=20,
            )
            if info and info.get("result"):
                for u in info["result"]:
                    h = u.get("handle")
                    r = int(u.get("rating", 0) or 0)
                    if h:
                        ratings_by_handle[h.lower()] = r if r > 0 else 1400
            if i + batch_size < len(handles):
                time.sleep(0.35)

    bundle = {
        "contestName": contest_info.get("name", f"Contest {contest_id}"),
        "rows": rows,
        "ratingsByHandle": ratings_by_handle,
    }
    _STANDINGS_CACHE[contest_id] = (now, bundle)
    return bundle


def predict_for_contest(
    contest_id: int,
    my_rating: int = 0,
    expected_rank: int | None = None,
    handle: str | None = None,
) -> dict:
    """
    Exact FFT prediction using real contest standings (BOTH points AND penalty!).
    Supports:
      - Auto-lookup by `handle` (if present in standings and `expected_rank` is None)
      - What-if simulation at any `expected_rank` and `my_rating`
    """
    bundle = _fetch_contest_standings_bundle(contest_id)
    rows = bundle["rows"]
    ratings_by_handle = bundle["ratingsByHandle"]

    handle_lower = handle.strip().lower() if handle and handle.strip() else None
    found_in_standings = False
    resolved_rank = expected_rank

    standings: list[tuple[str, float, int, int]] = []
    ordered_rows: list[tuple[int, float, int]] = []

    for row in rows:
        members = row.get("party", {}).get("members") or []
        if not members or not members[0].get("handle"):
            continue
        h = str(members[0]["handle"])
        rk = int(row.get("rank", 0) or 0)
        pts = float(row.get("points", 0.0) or 0.0)
        pen = int(row.get("penalty", 0) or 0)
        r = ratings_by_handle.get(h.lower(), 1400)
        ordered_rows.append((rk, pts, pen))

        if handle_lower and h.lower() == handle_lower and expected_rank is None:
            found_in_standings = True
            resolved_rank = rk
            user_r = my_rating if my_rating > 0 else r
            standings.append(("_ME_", pts, pen, user_r))
        else:
            standings.append((h, pts, pen, r))

    if not standings:
        raise RuntimeError("No rated participants found in contest standings.")

    er = my_rating if my_rating > 0 else 1400

    if not found_in_standings:
        if expected_rank is None or expected_rank <= 0:
            raise RuntimeError(
                f"Handle '{handle}' was not found in official standings for contest {contest_id}. "
                "Enter an Expected Rank to simulate."
            )
        # Place user cleanly at the exact requested rank using the (points, penalty) at that slot
        ordered_rows.sort(key=lambda x: (-x[1], x[2]))
        idx = max(0, min(expected_rank - 1, len(ordered_rows) - 1))
        _, target_pts, target_pen = ordered_rows[idx]
        resolved_rank = expected_rank
        standings.append(("_ME_", target_pts, target_pen, er))

    calc = CodeforcesRatingCalculator(standings)
    for c in calc.contestants:
        if c.party == "_ME_":
            perf = calc.calc_performance(c)
            eff_rating = c.rating
            return {
                "delta": c.delta,
                "performance": perf,
                "newRating": eff_rating + c.delta,
                "resolvedRank": int(resolved_rank or c.rank),
                "poolSize": len(standings),
                "contestName": bundle["contestName"],
                "exact": True,
                "margin": 0,
                "isRankOnePerf": c.rank <= 1.0,
            }

    raise RuntimeError("Could not compute rating change for contestant.")
