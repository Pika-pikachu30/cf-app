import json
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

import ai_service
import predictor
from auth import create_token, get_current_user, hash_password, verify_password
from database import get_db
from models import User
from schemas import (
    AiContestStrategyRequest,
    AiHintRequest,
    AiMentorRequest,
    AiRecommendationsRequest,
    ContestPredictionRequest,
    PredictionRequest,
    ProblemSummaryRequest,
    SaveHandleRequest,
    UserCreate,
    UserLogin,
)

router = APIRouter()


@router.get("/health")
def health():
    return {"status": "ok"}


@router.post("/predict-rating")
def predict_rating_api(req: PredictionRequest):
    try:
        return predictor.predict_from_latest_contest(
            req.currentRating, req.rank, req.division
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/predict-contest-rating")
def predict_contest_rating_api(req: ContestPredictionRequest):
    try:
        return predictor.predict_for_contest(
            contest_id=req.contestId,
            my_rating=req.currentRating,
            expected_rank=req.rank,
            handle=req.handle,
        )
    except RuntimeError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@router.post("/register", status_code=status.HTTP_201_CREATED)
def register(user: UserCreate, db: Session = Depends(get_db)):
    normalized_email = user.email.strip().lower()
    if db.query(User).filter(User.email == normalized_email).first():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="User already exists",
        )

    new_user = User(
        email=normalized_email,
        password=hash_password(user.password),
    )
    db.add(new_user)
    db.commit()
    return {"message": "User created"}


@router.post("/login")
def login(user: UserLogin, db: Session = Depends(get_db)):
    normalized_email = user.email.strip().lower()
    db_user = db.query(User).filter(User.email == normalized_email).first()

    if not db_user or not verify_password(user.password, db_user.password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials",
        )

    token = create_token(db_user.email)
    return {
        "token": token,
        "email": db_user.email,
        "handle": db_user.codeforces_handle,
    }


@router.get("/me")
def get_me(current_user: User = Depends(get_current_user)):
    return {
        "email": current_user.email,
        "handle": current_user.codeforces_handle,
    }


@router.post("/save_handle")
def save_handle(
    req: SaveHandleRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cleaned_handle = req.handle.strip()
    if not cleaned_handle:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Handle cannot be empty",
        )
    current_user.codeforces_handle = cleaned_handle
    db.commit()
    return {"message": "Handle saved", "handle": current_user.codeforces_handle}


# ── Authenticated Server-Side Gemini AI Routes ────────────────────────────────

def _handle_ai_call(fn):
    try:
        return fn()
    except ai_service.AIConfigError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    except ai_service.AIRequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=str(exc),
        ) from exc
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"AI service error: {exc}",
        ) from exc


def _sse_stream_response(chunk_gen_factory):
    def _event_iter():
        try:
            for chunk in chunk_gen_factory():
                yield f"data: {json.dumps({'chunk': chunk})}\n\n"
            yield f"data: {json.dumps({'done': True})}\n\n"
        except ai_service.AIConfigError as exc:
            yield f"data: {json.dumps({'error': str(exc)})}\n\n"
        except ai_service.AIRequestError as exc:
            yield f"data: {json.dumps({'error': str(exc)})}\n\n"
        except Exception as exc:
            yield f"data: {json.dumps({'error': f'AI service error: {exc}'})}\n\n"

    return StreamingResponse(
        _event_iter(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


@router.post("/ai/problem-summary/stream")
def ai_problem_summary_stream(
    req: ProblemSummaryRequest,
    current_user: User = Depends(get_current_user),
):
    return _sse_stream_response(
        lambda: ai_service.stream_problem_summary(
            req.name, req.contestId, req.index
        )
    )


@router.post("/ai/hint/stream")
def ai_hint_stream(
    req: AiHintRequest,
    current_user: User = Depends(get_current_user),
):
    return _sse_stream_response(
        lambda: ai_service.stream_hint(
            problem_name=req.problemName,
            contest_id=req.contestId,
            index=req.index,
            tags=req.tags,
            rating=req.rating,
            user_query=req.userQuery,
            history=[t.model_dump() for t in req.history],
            tutorial_context=req.tutorialContext,
        )
    )


@router.post("/ai/contest-strategy/stream")
def ai_contest_strategy_stream(
    req: AiContestStrategyRequest,
    current_user: User = Depends(get_current_user),
):
    return _sse_stream_response(
        lambda: ai_service.stream_contest_strategy(
            req.handle, req.contestId, req.analysis
        )
    )


@router.post("/ai/mentor/stream")
def ai_mentor_stream(
    req: AiMentorRequest,
    current_user: User = Depends(get_current_user),
):
    return _sse_stream_response(
        lambda: ai_service.stream_mentor_reply(
            handle=req.handle,
            user_message=req.userMessage,
            history=[t.model_dump() for t in req.history],
            recent_contests=req.recentContests,
            recent_submissions=req.recentSubmissions,
            lifetime_stats=req.lifetimeStats,
        )
    )


@router.post("/ai/problem-summary")
def ai_problem_summary(
    req: ProblemSummaryRequest,
    current_user: User = Depends(get_current_user),
):
    summary = _handle_ai_call(
        lambda: ai_service.generate_problem_summary(
            req.name, req.contestId, req.index
        )
    )
    return {"summary": summary}


@router.post("/ai/recommendations")
def ai_recommendations(
    req: AiRecommendationsRequest,
    current_user: User = Depends(get_current_user),
):
    items = _handle_ai_call(
        lambda: ai_service.generate_recommendations(
            req.candidates, req.weakTags, req.currentRating
        )
    )
    return {"recommendations": items}


@router.post("/ai/hint")
def ai_hint(
    req: AiHintRequest,
    current_user: User = Depends(get_current_user),
):
    reply = _handle_ai_call(
        lambda: ai_service.generate_hint(
            problem_name=req.problemName,
            contest_id=req.contestId,
            index=req.index,
            tags=req.tags,
            rating=req.rating,
            user_query=req.userQuery,
            history=[t.model_dump() for t in req.history],
            tutorial_context=req.tutorialContext,
        )
    )
    return {"reply": reply}


@router.post("/ai/contest-strategy")
def ai_contest_strategy(
    req: AiContestStrategyRequest,
    current_user: User = Depends(get_current_user),
):
    strategy = _handle_ai_call(
        lambda: ai_service.generate_contest_strategy(
            req.handle, req.contestId, req.analysis
        )
    )
    return {"strategy": strategy}


@router.post("/ai/mentor")
def ai_mentor(
    req: AiMentorRequest,
    current_user: User = Depends(get_current_user),
):
    reply = _handle_ai_call(
        lambda: ai_service.generate_mentor_reply(
            handle=req.handle,
            user_message=req.userMessage,
            history=[t.model_dump() for t in req.history],
            recent_contests=req.recentContests,
            recent_submissions=req.recentSubmissions,
            lifetime_stats=req.lifetimeStats,
        )
    )
    return {"reply": reply}
