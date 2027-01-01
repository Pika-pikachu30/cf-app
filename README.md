<div align="center">

# CP Mentor AI (Codeforces Companion)

**An analytics, FFT rating prediction, and AI coaching companion for competitive programmers on Codeforces**

[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev/)
[![FastAPI](https://img.shields.io/badge/FastAPI-005571?style=for-the-badge&logo=fastapi)](https://fastapi.tiangolo.com/)
[![Gemini](https://img.shields.io/badge/Gemini_AI-8E75B2?style=for-the-badge&logo=google&logoColor=white)](https://ai.google.dev/)

</div>

---

## Overview

CP Mentor AI pairs a cross-platform **Flutter** client (bundled **Plus Jakarta Sans** + **JetBrains Mono**, unified Midnight Obsidian + Electric Indigo dark theme) with a **FastAPI** backend that handles JWT authentication, $O(N \log N)$ FFT Codeforces rating & Carrot performance calculations, editorial scraping, and server-side **Google Gemini** AI mentoring.

---

## Features

### Analytics & Predictions
- **Dashboard & Streaks:** Deduplicated unique solved count (including tagless problems), current & peak rating, next-rank milestone progress bar, daily solve streak tracking, interactive difficulty bar chart (`fl_chart`), and tappable recent submissions.
- **FFT Rating Predictor (Quick & Contest Modes):**
  - **Quick Mode:** Averages Mike Mirzayanov's $O(N \log N)$ FFT ELO calculation across recent division rounds (`Div. 1–4`, `Edu`) using pre-contest ratings and reports real sample spread.
  - **Contest Mode:** Runs server-side FFT directly on official `contest.standings` using both `points` and `penalty` (accurate for ICPC-scored Div. 3 / Div. 4 / Edu rounds), with automatic rank lookup by Codeforces handle.
  - **Carrot Performance Rating:** Binary-searches the true zero-delta performance rating alongside predicted rating delta.
- **Topic Mastery & 365-Day Heatmap:**
  - Honest **0–100 Mastery Score** combining unique problem volume, Bayesian solve reliability, and difficulty solved vs your rating (topics with `< 3` unique solved problems remain marked **Unproven** rather than inflating to 100%).
  - Mon–Sun aligned 365-day activity heatmap including today, with tap-to-inspect daily totals.
- **Contest Timeline & Full Contest Debrief:**
  - Interactive `fl_chart` Rating Journey with peak rating, best rank, and biggest gain summary.
  - Strict separation of live `CONTESTANT` solves from `PRACTICE` upsolves.
  - Full contest problem roster (`A–F`), live pacing timeline, recommended next upsolve target, wrong-verdict donut chart, takeaway chips, and AI tactical debrief.

### Practice, Social & AI Coaching
- **Practice & Upsolve Queue:** Automatically queues live contest problems you attempted but haven't accepted yet, recommends weak-tag problems near your rating, and lets you jump to any problem by Contest ID + Index (including `C1`, `C2`, `D1`, `D2`, `H`, etc.).
- **Solved Archive:** Search by problem name, contest ID, or tag, filter dynamically across all solved ratings and tags, sort by Newest / Hardest / Easiest, and tap any card to open problem details.
- **Friends Leaderboard & Head-to-Head:** Single batched `user.info` fetch, validated handle additions, ranked leaderboard including yourself, and a Head-to-Head sheet comparing ratings, streaks, common solves, and problems your friend solved that you haven't.
- **Server-Side AI Mentor & Socratic Hint Coach:**
  - All Gemini calls run strictly on the FastAPI backend so API keys are never bundled into the client.
  - Maintains proper alternating `user`/`model` chat turns, caches lifetime profile summaries per session, and grounds hints in scraped Codeforces editorials when available.

---

## Tech Stack

| Layer | Technology | Purpose |
|---|---|---|
| Frontend | Flutter / Dart, `fl_chart`, `flutter_markdown` | Cross-platform UI (Web, Android, iOS, Desktop) |
| Fonts | Plus Jakarta Sans & JetBrains Mono (bundled) | Offline-ready UI & monospace numeric typography |
| Backend | FastAPI + Uvicorn + NumPy | JWT auth, FFT rating engine, editorial scraper, Gemini gateway |
| Database | SQLite (local default) / PostgreSQL (`DATABASE_URL`) + SQLAlchemy + Alembic | User accounts & linked Codeforces handles |
| AI | Google Gemini REST API (`gemini-2.5-flash` default) | Server-side mentor chat, hints, recommendations, contest strategy |

---

## Getting Started Locally

### Prerequisites
- **Python 3.11+** (tested on Python 3.14)
- **Flutter SDK** (`^3.6.1`, or Docker with `ghcr.io/cirruslabs/flutter:stable`)
- Optional: **[Gemini API Key](https://aistudio.google.com/)** for AI features (all non-AI analytics and FFT predictions work without it)

### 1. Configure & Run the FastAPI Backend

```bash
cd codeforces_tool_app_server_bk/server

# Create and copy environment config
cp .env.example .env
# Edit .env to set SECRET_KEY and GEMINI_API_KEY (DATABASE_URL defaults to local SQLite)

# Create a virtual environment and install dependencies
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# Start the backend server
uvicorn main:app --reload --host 127.0.0.1 --port 8000
```

Interactive API docs are available at `http://127.0.0.1:8000/docs`.

### 2. Run the Flutter Frontend

```bash
# From the repository root (cf-app/)
flutter pub get

# Run natively or on web (override API_BASE_URL if backend is remote or on Android emulator 10.0.2.2)
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000
# Or for Web:
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

#### Environment Variables (`server/.env`)

| Variable | Required | Default | Description |
|---|---|---|---|
| `DATABASE_URL` | No | `sqlite:///./codeforces_app.db` | SQLAlchemy DB URL (supports PostgreSQL in production) |
| `SECRET_KEY` | Recommended | Dev fallback | HS256 JWT signing secret |
| `JWT_EXPIRE_MINUTES` | No | `10080` (7 days) | Access token lifetime in minutes |
| `ALLOWED_ORIGINS` | No | `*` (no credentials) | Comma-separated CORS origins for production |
| `GEMINI_API_KEY` | For AI | Empty | Server-side Google Gemini API key |
| `GEMINI_MODEL` | No | `gemini-2.5-flash` | Gemini model ID |

---

## Backend API Endpoints

| Method | Endpoint | Auth | Purpose |
|---|---|---|---|
| `GET` | `/health` | Public | Health check |
| `POST` | `/register` | Public | Register account (`email`, `password >= 6`) |
| `POST` | `/login` | Public | Authenticate & receive Bearer JWT + linked handle |
| `GET` | `/me` | Bearer JWT | Verify session and fetch current user email & handle |
| `POST` | `/save_handle` | Bearer JWT | Link or update the authenticated user's Codeforces handle |
| `POST` | `/predict-rating` | Public | Quick Mode FFT delta & Carrot performance over recent division rounds |
| `POST` | `/predict-contest-rating` | Public | Exact Contest Mode FFT delta & performance using official `(points, penalty)` standings |
| `GET` | `/get_tutorial` | Public | Scrape Codeforces editorial section for a contest problem |
| `POST` | `/ai/problem-summary` | Bearer JWT | Generate problem overview |
| `POST` | `/ai/recommendations` | Bearer JWT | Rank weak-tag candidate problems |
| `POST` | `/ai/hint` | Bearer JWT | Socratic multi-turn problem hints |
| `POST` | `/ai/contest-strategy` | Bearer JWT | Post-contest tactical strategy |
| `POST` | `/ai/mentor` | Bearer JWT | Profile-aware CP mentor chat |

---

## Running Tests

```bash
# Backend pytest suite (auth, JWT guards, AI role handling, FFT & Carrot performance)
cd codeforces_tool_app_server_bk/server
.venv/bin/pytest -v test_p0.py

# Flutter static analysis & unit/widget tests
cd ../../
flutter analyze
flutter test
```

---

## Project Structure

```text
cf-app/
├── assets/
│   ├── fonts/                                  # Bundled PlusJakartaSans & JetBrainsMono
│   └── icon/logo.jpg
├── codeforces_tool_app_server_bk/
│   └── server/
│       ├── .env.example                        # Environment configuration template
│       ├── ai_service.py                       # Server-side Gemini REST client & prompts
│       ├── auth.py                             # bcrypt hashing & PyJWT Bearer auth
│       ├── database.py                         # SQLite/PostgreSQL SQLAlchemy setup
│       ├── main.py                             # FastAPI app, CORS & editorial scraper
│       ├── models.py                           # User ORM model
│       ├── predictor.py                        # FFT ELO + Carrot performance engine
│       ├── routes.py                           # Auth, predictor & AI routes
│       ├── schemas.py                          # Pydantic request validation models
│       ├── test_p0.py                          # Backend pytest test suite
│       └── requirements.txt
├── lib/
│   ├── dashboard/
│   │   ├── activity_list.dart                  # Tappable recent submissions
│   │   ├── dashboard_page.dart                 # Hero profile, KPIs, charts & overview
│   │   ├── rating_chart.dart                   # fl_chart difficulty distribution
│   │   ├── rating_predictor_widget.dart        # Quick & Contest Mode FFT predictor
│   │   └── stats_card.dart                     # Reusable KPI stat tile
│   ├── navigation/
│   │   └── bottom_nav.dart                     # 5-tab IndexedStack navigation shell
│   ├── services/
│   │   └── cf_repository.dart                  # Shared CF cache, Mastery & Debrief engine
│   ├── settings/
│   │   └── settings_page.dart                  # Handle switch, re-sync, cache & logout
│   ├── theme/
│   │   └── app_theme.dart                      # Unified Obsidian + Indigo design tokens
│   ├── ai_hint_page.dart                       # Socratic problem hint coach
│   ├── ai_mentor_page.dart                     # Profile-aware AI mentor chat
│   ├── api_service.dart                        # Backend & Codeforces HTTP client
│   ├── codeforces_page.dart                    # Handle verification & linking
│   ├── contest_analysis_page.dart              # Full contest debrief & pacing timeline
│   ├── friends_comparison_page.dart            # Batched leaderboard & Head-to-Head sheet
│   ├── login_page.dart
│   ├── main.dart
│   ├── problem_details_page.dart               # Problem overview, CF link & hint launcher
│   ├── rating_progress_page.dart               # Rating Journey chart & contest history
│   ├── recommendation_page.dart                # Upsolve queue, manual search & AI picks
│   ├── register_page.dart
│   ├── solved_problems_page.dart               # Searchable & filterable solved archive
│   ├── splash_page.dart                        # Session verification & cache warmup
│   └── topic_analysis_page.dart                # 365-day heatmap & Topic Mastery
├── test/
│   └── widget_test.dart                        # Analytics & widget unit tests
├── web/index.html
└── pubspec.yaml
```

---

## Acknowledgements & License

- Codeforces API & platform by Mike Mirzayanov
- FFT ELO & Performance rating math inspired by [Carrot](https://github.com/nicklashansen/carrot) and [TLE](https://github.com/cheran-senthil/TLE)
- Licensed under the terms in [LICENSE](LICENSE)
