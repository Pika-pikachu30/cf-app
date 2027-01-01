import json
import os
import re
import threading
import time
from typing import Any

import requests
from dotenv import load_dotenv

load_dotenv()

_PLACEHOLDER_KEYS = {
    "",
    "YOUR_GEMINI_API_KEY_HERE",
    "your_gemini_api_key_here",
    "put-my-api-key-here",
}


_DEFAULT_FALLBACK_MODELS = [
    "gemini-helium",
    "gemini-4-hydrogen",
    "gemini-3-flash-preview",
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
]

_TRANSIENT_HTTP_CODES = {429, 500, 502, 503, 504}

# Thread-safe circuit-breaker cooldown tracker: model -> monotonic expiry timestamp
_COOLDOWN_LOCK = threading.Lock()
_MODEL_COOLDOWNS: dict[str, float] = {}


def reset_model_cooldowns() -> None:
    with _COOLDOWN_LOCK:
        _MODEL_COOLDOWNS.clear()


def _cooldown_remaining(model: str) -> float:
    with _COOLDOWN_LOCK:
        expires = _MODEL_COOLDOWNS.get(model, 0.0)
        remaining = expires - time.monotonic()
        if remaining <= 0:
            _MODEL_COOLDOWNS.pop(model, None)
            return 0.0
        return remaining


def _mark_cooldown(model: str, seconds: float, reason: str) -> None:
    with _COOLDOWN_LOCK:
        _MODEL_COOLDOWNS[model] = time.monotonic() + seconds
    print(f"[AI Circuit Breaker] Cooling down '{model}' for {int(seconds)}s ({reason})")


def _clear_cooldown(model: str) -> None:
    with _COOLDOWN_LOCK:
        _MODEL_COOLDOWNS.pop(model, None)


class AIConfigError(Exception):
    """Raised when GEMINI_API_KEY is missing or unconfigured on the server."""


class AIRequestError(Exception):
    """Raised when the upstream Gemini API call fails."""


def _get_gemini_config() -> tuple[str, list[str], str]:
    # Reload .env on live server requests so edits take effect without restarting uvicorn
    if not os.environ.get("PYTEST_CURRENT_TEST"):
        env_path = os.path.join(os.path.dirname(__file__), ".env")
        if os.path.exists(env_path):
            load_dotenv(env_path, override=True)

    api_key = os.environ.get("GEMINI_API_KEY", "").strip().strip('"').strip("'")
    if api_key in _PLACEHOLDER_KEYS:
        raise AIConfigError(
            "AI features are not configured on the server. "
            "Set a valid GEMINI_API_KEY in server/.env."
        )
    primary = (
        os.environ.get("GEMINI_MODEL", "gemini-helium")
        .strip()
        .strip('"')
        .strip("'")
        or "gemini-helium"
    )

    raw_fallbacks = os.environ.get("GEMINI_FALLBACK_MODELS", "").strip()
    if raw_fallbacks:
        fallbacks = [
            m.strip().strip('"').strip("'")
            for m in raw_fallbacks.split(",")
            if m.strip()
        ]
    else:
        fallbacks = list(_DEFAULT_FALLBACK_MODELS)

    # Deduplicate while preserving primary first, then fallbacks
    model_chain: list[str] = []
    for m in [primary, *fallbacks]:
        if m and m not in model_chain:
            model_chain.append(m)

    thinking_level = (
        os.environ.get("GEMINI_THINKING_LEVEL", "MEDIUM")
        .strip()
        .strip('"')
        .strip("'")
        .upper()
    )
    return api_key, model_chain, thinking_level


def build_gemini_contents(
    history: list[dict[str, str]],
    user_message: str,
) -> list[dict[str, Any]]:
    """
    Build properly alternating Gemini `contents` turns (`user` / `model`).
    - Drops empty turns.
    - Merges consecutive same-role turns so Gemini never rejects malformed chats.
    - Avoids duplicating `user_message` if the caller accidentally left it at the tail.
    """
    normalized: list[dict[str, str]] = []
    for turn in history:
        role = turn.get("role", "user")
        if role not in ("user", "model"):
            role = "user"
        text = (turn.get("text") or "").strip()
        if not text:
            continue
        if normalized and normalized[-1]["role"] == role:
            normalized[-1]["text"] += "\n\n" + text
        else:
            normalized.append({"role": role, "text": text})

    cleaned_message = user_message.strip()
    if cleaned_message:
        if (
            normalized
            and normalized[-1]["role"] == "user"
            and normalized[-1]["text"].strip() == cleaned_message
        ):
            pass  # Already at tail; do not duplicate
        elif normalized and normalized[-1]["role"] == "user":
            normalized[-1]["text"] += "\n\n" + cleaned_message
        else:
            normalized.append({"role": "user", "text": cleaned_message})

    # Gemini expects the first turn in `contents` to be `user`
    while normalized and normalized[0]["role"] != "user":
        normalized.pop(0)

    return [
        {"role": turn["role"], "parts": [{"text": turn["text"]}]}
        for turn in normalized
    ]


def _supports_thinking_level(model: str) -> bool:
    m = model.lower()
    return (
        m.startswith("gemini-3")
        or m.startswith("gemini-4")
        or "helium" in m
        or "neon" in m
        or "carbon" in m
        or "hydrogen" in m
        or "argon" in m
    )


def _build_payload(
    *,
    system_instruction: str,
    contents: list[dict[str, Any]],
    model: str,
    thinking_level: str,
    include_thinking_config: bool = True,
) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "system_instruction": {"parts": [{"text": system_instruction}]},
        "contents": contents,
    }
    if not include_thinking_config:
        return payload

    if _supports_thinking_level(model) and thinking_level in {
        "MINIMAL",
        "LOW",
        "MEDIUM",
        "HIGH",
        "XHIGH",
    }:
        level = thinking_level
        # Only helium/neon/hydrogen support MINIMAL/XHIGH; clamp safely on others
        if level == "MINIMAL" and "helium" not in model.lower():
            level = "LOW"
        elif level == "XHIGH" and not any(
            k in model.lower() for k in ("helium", "neon", "hydrogen")
        ):
            level = "HIGH"
        payload["generationConfig"] = {
            "thinkingConfig": {"thinkingLevel": level}
        }
    elif model == "gemini-2.5-flash":
        payload["generationConfig"] = {
            "thinkingConfig": {"thinkingBudget": 512}
        }
    return payload


def _extract_error_message(res: requests.Response) -> str:
    detail = res.text[:300]
    try:
        err_json = res.json()
        msg = err_json.get("error", {}).get("message")
        if msg:
            return str(msg)
    except Exception:
        pass
    return detail


def _get_runtime_tuning() -> tuple[float, float]:
    try:
        model_timeout = float(os.environ.get("GEMINI_MODEL_TIMEOUT", "12").strip())
    except ValueError:
        model_timeout = 12.0
    try:
        cooldown_sec = float(os.environ.get("GEMINI_COOLDOWN_SECONDS", "180").strip())
    except ValueError:
        cooldown_sec = 180.0
    return max(5.0, model_timeout), max(5.0, cooldown_sec)


def call_gemini(
    *,
    system_instruction: str,
    user_message: str,
    history: list[dict[str, str]] | None = None,
    timeout: float | None = None,
) -> str:
    api_key, model_chain, thinking_level = _get_gemini_config()
    default_timeout, cooldown_seconds = _get_runtime_tuning()
    per_model_timeout = timeout if timeout is not None else default_timeout
    contents = build_gemini_contents(history or [], user_message)

    # Try healthy (non-cooled-down) models first; only touch cooled-down models if all are down
    healthy_models: list[str] = []
    cooled_models: list[tuple[float, str]] = []
    for m in model_chain:
        rem = _cooldown_remaining(m)
        if rem > 0:
            cooled_models.append((rem, m))
        else:
            healthy_models.append(m)

    if healthy_models:
        ordered_models = healthy_models
    else:
        # All models are in cooldown — try the ones closest to recovery first
        cooled_models.sort(key=lambda x: x[0])
        ordered_models = [m for _, m in cooled_models]

    last_error = "No Gemini models available."

    for idx, model in enumerate(ordered_models):
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model}:generateContent"
        )
        req_timeout = (5.0, per_model_timeout)
        payload = _build_payload(
            system_instruction=system_instruction,
            contents=contents,
            model=model,
            thinking_level=thinking_level,
            include_thinking_config=True,
        )

        try:
            res = requests.post(
                url,
                params={"key": api_key},
                json=payload,
                timeout=req_timeout,
            )
        except requests.RequestException as exc:
            last_error = f"{model}: network/timeout error ({exc})"
            _mark_cooldown(model, cooldown_seconds, "timeout/network error")
            continue

        # If a model rejects thinkingConfig with 400, retry that same model cleanly without it
        if res.status_code == 400 and "generationConfig" in payload:
            err_msg = _extract_error_message(res)
            if "thinking" in err_msg.lower():
                retry_payload = _build_payload(
                    system_instruction=system_instruction,
                    contents=contents,
                    model=model,
                    thinking_level=thinking_level,
                    include_thinking_config=False,
                )
                try:
                    res = requests.post(
                        url,
                        params={"key": api_key},
                        json=retry_payload,
                        timeout=req_timeout,
                    )
                except requests.RequestException as exc:
                    last_error = f"{model}: network/timeout error ({exc})"
                    _mark_cooldown(model, cooldown_seconds, "timeout/network error")
                    continue

        if res.status_code == 200:
            data = res.json()
            candidates = data.get("candidates") or []
            if not candidates:
                last_error = f"{model}: returned no candidates"
                continue
            parts = candidates[0].get("content", {}).get("parts") or []
            text = "".join(
                p.get("text", "") for p in parts if not p.get("thought")
            ).strip()
            if not text:
                text = "".join(p.get("text", "") for p in parts).strip()
            if text:
                _clear_cooldown(model)
                if idx > 0 or model != model_chain[0]:
                    print(f"[AI Fallback] Served successfully using '{model}'.")
                return text
            last_error = f"{model}: returned empty response"
            continue

        detail = _extract_error_message(res)

        # Fail fast on auth/key errors so we don't spam bad keys across fallback models
        if res.status_code in (401, 403) or (
            res.status_code == 400 and "api key" in detail.lower()
        ):
            raise AIRequestError(f"Gemini API error ({res.status_code}): {detail}")

        # Transient spikes (503 high demand, 429 quota, 500/502/504) or 404 -> cooldown + fallback
        if res.status_code in _TRANSIENT_HTTP_CODES or res.status_code == 404:
            last_error = f"Gemini API ({model}, HTTP {res.status_code}): {detail}"
            _mark_cooldown(
                model,
                cooldown_seconds * (5 if res.status_code == 404 else 1),
                f"HTTP {res.status_code}",
            )
            continue

        raise AIRequestError(f"Gemini API error ({res.status_code}): {detail}")

    raise AIRequestError(
        f"All configured Gemini models ({', '.join(model_chain)}) are currently busy or unavailable. "
        f"Last error: {last_error}"
    )


def _iter_gemini_sse_chunks(
    res: requests.Response,
    *,
    first_token_deadline: float | None = None,
):
    """Yield non-thought text chunks from Gemini's `?alt=sse` response stream."""
    emitted = False
    for raw_line in res.iter_lines(decode_unicode=True):
        if (
            not emitted
            and first_token_deadline is not None
            and time.monotonic() > first_token_deadline
        ):
            raise requests.ReadTimeout(
                "Timed out waiting for first visible token"
            )
        if not raw_line:
            continue
        line = raw_line.strip()
        if not line.startswith("data:"):
            continue
        data_str = line[5:].strip()
        if not data_str or data_str == "[DONE]":
            continue
        try:
            payload = json.loads(data_str)
        except json.JSONDecodeError:
            continue
        candidates = payload.get("candidates") or []
        if not candidates:
            continue
        parts = candidates[0].get("content", {}).get("parts") or []
        for p in parts:
            if p.get("thought"):
                continue
            chunk = p.get("text")
            if chunk:
                emitted = True
                yield chunk


def stream_gemini(
    *,
    system_instruction: str,
    user_message: str,
    history: list[dict[str, str]] | None = None,
    timeout: float | None = None,
):
    """
    Yield text chunks from Gemini `:streamGenerateContent?alt=sse` with
    fast failover timeout + 60s circuit-breaker cooldown across the model chain.
    """
    api_key, model_chain, thinking_level = _get_gemini_config()
    default_timeout, cooldown_seconds = _get_runtime_tuning()
    per_model_timeout = timeout if timeout is not None else default_timeout
    contents = build_gemini_contents(history or [], user_message)

    healthy_models: list[str] = []
    cooled_models: list[tuple[float, str]] = []
    for m in model_chain:
        rem = _cooldown_remaining(m)
        if rem > 0:
            cooled_models.append((rem, m))
        else:
            healthy_models.append(m)

    if healthy_models:
        ordered_models = healthy_models
    else:
        cooled_models.sort(key=lambda x: x[0])
        ordered_models = [m for _, m in cooled_models]

    last_error = "No Gemini models available."

    for idx, model in enumerate(ordered_models):
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model}:streamGenerateContent"
        )
        req_timeout = (5.0, per_model_timeout)
        payload = _build_payload(
            system_instruction=system_instruction,
            contents=contents,
            model=model,
            thinking_level=thinking_level,
            include_thinking_config=True,
        )

        emitted_any = False
        try:
            res = requests.post(
                url,
                params={"alt": "sse", "key": api_key},
                json=payload,
                timeout=req_timeout,
                stream=True,
            )
        except requests.RequestException as exc:
            last_error = f"{model}: network/timeout error ({exc})"
            _mark_cooldown(model, cooldown_seconds, "stream timeout/network error")
            continue

        # Retry without thinkingConfig if model rejects it with 400
        if res.status_code == 400 and "generationConfig" in payload:
            err_msg = _extract_error_message(res)
            res.close()
            if "thinking" in err_msg.lower():
                retry_payload = _build_payload(
                    system_instruction=system_instruction,
                    contents=contents,
                    model=model,
                    thinking_level=thinking_level,
                    include_thinking_config=False,
                )
                try:
                    res = requests.post(
                        url,
                        params={"alt": "sse", "key": api_key},
                        json=retry_payload,
                        timeout=req_timeout,
                        stream=True,
                    )
                except requests.RequestException as exc:
                    last_error = f"{model}: network/timeout error ({exc})"
                    _mark_cooldown(
                        model, cooldown_seconds, "stream timeout/network error"
                    )
                    continue
            else:
                if "api key" in err_msg.lower():
                    raise AIRequestError(f"Gemini API error (400): {err_msg}")
                raise AIRequestError(f"Gemini API error (400): {err_msg}")

        if res.status_code == 200:
            first_token_deadline = time.monotonic() + per_model_timeout
            try:
                for chunk in _iter_gemini_sse_chunks(
                    res, first_token_deadline=first_token_deadline
                ):
                    if not emitted_any:
                        _clear_cooldown(model)
                        if idx > 0 or model != model_chain[0]:
                            print(f"[AI Stream Fallback] Streaming via '{model}'.")
                        emitted_any = True
                    yield chunk
            except requests.RequestException as exc:
                res.close()
                if emitted_any:
                    return  # Already delivered partial stream; end cleanly
                last_error = f"{model}: stream interrupted ({exc})"
                _mark_cooldown(model, cooldown_seconds, "stream read timeout")
                continue
            finally:
                res.close()

            if emitted_any:
                return
            last_error = f"{model}: empty stream"
            continue

        detail = _extract_error_message(res)
        status_code = res.status_code
        res.close()

        if status_code in (401, 403) or (
            status_code == 400 and "api key" in detail.lower()
        ):
            raise AIRequestError(f"Gemini API error ({status_code}): {detail}")

        if status_code in _TRANSIENT_HTTP_CODES or status_code == 404:
            last_error = f"Gemini API ({model}, HTTP {status_code}): {detail}"
            _mark_cooldown(
                model,
                cooldown_seconds * (5 if status_code == 404 else 1),
                f"HTTP {status_code}",
            )
            continue

        raise AIRequestError(f"Gemini API error ({status_code}): {detail}")

    raise AIRequestError(
        f"All configured Gemini models ({', '.join(model_chain)}) are currently busy or unavailable. "
        f"Last error: {last_error}"
    )


def _problem_summary_prompts(name: str, contest_id: int, index: str) -> tuple[str, str]:
    system_instruction = (
        "You are a concise competitive programming assistant. "
        "Never fabricate constraints or input formats you are not certain about; "
        "if you do not know the exact problem statement with certainty, clearly say so "
        "and advise opening the official Codeforces statement."
    )
    prompt = (
        f"Summarize Codeforces problem '{name}' ({contest_id}{index}) in 5 to 8 concise sentences:\n"
        "1. Core task\n"
        "2. Key difficulty / algorithmic idea (no full solution spoilers)\n"
        "3. Input/output goal\n"
        "4. Use **bold** for key terms and standard LaTeX math with `$...$` for inline expressions "
        "(e.g., `$a_i + X$`, `$a_i \\le V$`, `$2 \\cdot 10^5$`, `$\\mathcal{O}(N \\log N)$`) "
        "and `$$...$$` for key standalone formulas.\n"
        "If you are not sure about the exact statement of this specific problem, "
        "state that clearly instead of guessing."
    )
    return system_instruction, prompt


def generate_problem_summary(name: str, contest_id: int, index: str) -> str:
    sys_inst, prompt = _problem_summary_prompts(name, contest_id, index)
    return call_gemini(system_instruction=sys_inst, user_message=prompt)


def stream_problem_summary(name: str, contest_id: int, index: str):
    sys_inst, prompt = _problem_summary_prompts(name, contest_id, index)
    yield from stream_gemini(system_instruction=sys_inst, user_message=prompt)


def generate_recommendations(
    candidates: list[dict[str, Any]],
    weak_tags: list[str],
    current_rating: int,
) -> list[dict[str, Any]]:
    if not candidates:
        return []

    candidate_lines = "\n".join(
        f"[{i}] {c.get('name', 'Unknown')} "
        f"(Rating: {c.get('rating', '?')}, Tags: {c.get('tags', [])})"
        for i, c in enumerate(candidates)
    )
    prompt = (
        "TASK: Select up to 5 problems from the list below.\n"
        "RULES:\n"
        f"1. Prioritize problems near or slightly above rating {current_rating}.\n"
        f"2. Focus on weak topics when available: {', '.join(weak_tags) or 'general practice'}.\n"
        '3. Return ONLY a valid JSON array of objects: [{"index": int, "reason": "string"}]\n\n'
        f"LIST:\n{candidate_lines}"
    )

    raw = call_gemini(
        system_instruction="You are a Codeforces coach. Output ONLY valid JSON with no markdown fences.",
        user_message=prompt,
    )
    cleaned = re.sub(r"```json|```", "", raw).strip()
    parsed = json.loads(cleaned)
    if not isinstance(parsed, list):
        return []

    selected: list[dict[str, Any]] = []
    seen_indices: set[int] = set()
    for item in parsed:
        if not isinstance(item, dict):
            continue
        idx = item.get("index")
        if (
            isinstance(idx, int)
            and 0 <= idx < len(candidates)
            and idx not in seen_indices
        ):
            seen_indices.add(idx)
            entry = dict(candidates[idx])
            entry["aiReason"] = str(item.get("reason") or "Recommended for your profile.")
            selected.append(entry)
    return selected


def _hint_system_prompt(
    *,
    problem_name: str,
    contest_id: int,
    index: str,
    tags: list[Any],
    rating: int,
    tutorial_context: str | None,
) -> str:
    tag_str = ", ".join(str(t) for t in tags) if tags else "unknown"
    socratic_prompt = (
        f"You are a Socratic Competitive Programming Coach for Codeforces problem "
        f"'{problem_name}' ({contest_id}{index}, rating {rating}, tags: {tag_str}).\n"
        "RULES:\n"
        "- Give progressive, small hints rather than spoiling the full solution or pasting complete code, "
        "unless the student explicitly asks for the full solution.\n"
        "- Use **bold** for key terms, inline LaTeX `$...$` for variables/math/complexity "
        "(e.g., `$a_i \\le V$`, `$\\mathcal{O}(n \\log n)$`), and `$$...$$` for standalone recurrences or equations.\n"
    )
    if tutorial_context and tutorial_context.strip():
        socratic_prompt += (
            f"\nOFFICIAL TUTORIAL CONTEXT PROVIDED:\n{tutorial_context[:4000]}\n\n"
            "Start your first hint with '[Source: Editorial]'. "
            "If you fall back to general knowledge, tag with '[Source: Internal Knowledge]'."
        )
    else:
        socratic_prompt += (
            "\nNo official tutorial was retrieved. Use your knowledge carefully and "
            "tag your response with '[Source: Internal Knowledge]'."
        )
    return socratic_prompt


def generate_hint(
    *,
    problem_name: str,
    contest_id: int,
    index: str,
    tags: list[Any],
    rating: int,
    user_query: str,
    history: list[dict[str, str]],
    tutorial_context: str | None,
) -> str:
    socratic_prompt = _hint_system_prompt(
        problem_name=problem_name,
        contest_id=contest_id,
        index=index,
        tags=tags,
        rating=rating,
        tutorial_context=tutorial_context,
    )
    return call_gemini(
        system_instruction=socratic_prompt,
        user_message=user_query,
        history=history,
    )


def stream_hint(
    *,
    problem_name: str,
    contest_id: int,
    index: str,
    tags: list[Any],
    rating: int,
    user_query: str,
    history: list[dict[str, str]],
    tutorial_context: str | None,
):
    socratic_prompt = _hint_system_prompt(
        problem_name=problem_name,
        contest_id=contest_id,
        index=index,
        tags=tags,
        rating=rating,
        tutorial_context=tutorial_context,
    )
    yield from stream_gemini(
        system_instruction=socratic_prompt,
        user_message=user_query,
        history=history,
    )


def _contest_strategy_prompts(
    handle: str,
    contest_id: int,
    analysis: dict[str, Any],
) -> tuple[str, str]:
    contest_info = analysis.get("contest_info") or analysis.get("last_contest")
    prompt = (
        f"USER: {handle} (Contest {contest_id})\n\n"
        f"First solved problem:\n{analysis.get('solved_first')}\n\n"
        f"Failed difficulty counts:\n{analysis.get('failed_difficulties')}\n\n"
        f"Common mistakes (verdicts):\n{analysis.get('mistakes')}\n\n"
        f"Contest rating result:\n{contest_info}\n\n"
        "TASK:\n"
        "Give a sharp, practical strategy with bullet points covering:\n"
        "- What problems to start with\n"
        "- What to avoid early\n"
        "- What to practice before the next contest"
    )
    system_instruction = (
        "You are a world-class Competitive Programming coach. "
        "Analyze contest performance and give concise, actionable advice. "
        "Use standard LaTeX (`$...$`) whenever writing mathematical formulas or complexity bounds."
    )
    return system_instruction, prompt


def generate_contest_strategy(
    handle: str,
    contest_id: int,
    analysis: dict[str, Any],
) -> str:
    sys_inst, prompt = _contest_strategy_prompts(handle, contest_id, analysis)
    return call_gemini(system_instruction=sys_inst, user_message=prompt)


def stream_contest_strategy(
    handle: str,
    contest_id: int,
    analysis: dict[str, Any],
):
    sys_inst, prompt = _contest_strategy_prompts(handle, contest_id, analysis)
    yield from stream_gemini(system_instruction=sys_inst, user_message=prompt)


def _mentor_system_prompt(
    *,
    handle: str,
    recent_contests: list[dict[str, Any]],
    recent_submissions: list[dict[str, Any]],
    lifetime_stats: dict[str, Any],
) -> str:
    contest_summary = "\n".join(
        f"- {c.get('contestName', 'Contest')}: Rank {c.get('rank', '?')}, "
        f"Rating Change: {(c.get('newRating', 0) - c.get('oldRating', 0)):+d}"
        for c in recent_contests
    ) or "- No recent rated contests."

    sub_summary = "\n".join(
        f"- {s.get('name', 'Problem')} ({s.get('rating', 'Unrated')}): {s.get('verdict', 'UNKNOWN')}"
        for s in recent_submissions
    ) or "- No recent submissions."

    weak_tags = lifetime_stats.get("top_weak_tags") or []
    weak_tags_str = ", ".join(str(t) for t in weak_tags) if weak_tags else "None identified"

    return (
        f"You are an expert Competitive Programming Mentor for Codeforces user '{handle}'.\n\n"
        f"RECENT CONTEST PERFORMANCE (Last 4):\n{contest_summary}\n\n"
        f"RECENT SUBMISSION ACTIVITY (Last 20):\n{sub_summary}\n\n"
        "STUDENT LIFETIME STATS:\n"
        f"- Unique Problems Solved: {lifetime_stats.get('total_solved', 0)}\n"
        f"- Total Submissions: {lifetime_stats.get('total_submissions', 0)}\n"
        f"- Acceptance Rate: {lifetime_stats.get('accuracy', '0.0')}%\n"
        f"- Peak Problem Difficulty Solved: {lifetime_stats.get('hardest_solved', 0)}\n"
        f"- Historical Weak Tags: {weak_tags_str}\n\n"
        "RESPONSE RULES:\n"
        "1. Greetings ('hi', 'hello'): ONE friendly sentence + ONE clarifying question, then stop.\n"
        "2. Normal questions: 3-6 concise bullet points, no walls of text.\n"
        "3. Long explanations ONLY if the user explicitly asks.\n"
        "4. Base advice on their actual rating trend, recent submissions, and weak tags.\n"
        "5. Use standard LaTeX (`$...$` inline, `$$...$$` display) for mathematical formulas, inequalities, and complexity notation."
    )


def generate_mentor_reply(
    *,
    handle: str,
    user_message: str,
    history: list[dict[str, str]],
    recent_contests: list[dict[str, Any]],
    recent_submissions: list[dict[str, Any]],
    lifetime_stats: dict[str, Any],
) -> str:
    system_instruction = _mentor_system_prompt(
        handle=handle,
        recent_contests=recent_contests,
        recent_submissions=recent_submissions,
        lifetime_stats=lifetime_stats,
    )
    return call_gemini(
        system_instruction=system_instruction,
        user_message=user_message,
        history=history,
    )


def stream_mentor_reply(
    *,
    handle: str,
    user_message: str,
    history: list[dict[str, str]],
    recent_contests: list[dict[str, Any]],
    recent_submissions: list[dict[str, Any]],
    lifetime_stats: dict[str, Any],
):
    system_instruction = _mentor_system_prompt(
        handle=handle,
        recent_contests=recent_contests,
        recent_submissions=recent_submissions,
        lifetime_stats=lifetime_stats,
    )
    yield from stream_gemini(
        system_instruction=system_instruction,
        user_message=user_message,
        history=history,
    )
