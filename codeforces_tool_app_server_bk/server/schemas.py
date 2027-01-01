from typing import Any, Literal
from pydantic import BaseModel, EmailStr, Field


class UserCreate(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=6, max_length=72)


class UserLogin(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=1, max_length=72)


class SaveHandleRequest(BaseModel):
    handle: str = Field(..., min_length=1, max_length=64)


class PredictionRequest(BaseModel):
    currentRating: int
    rank: int = Field(..., ge=1)
    division: str = Field(..., min_length=1, max_length=32)


class ContestPredictionRequest(BaseModel):
    contestId: int = Field(..., ge=1)
    currentRating: int = 0
    rank: int | None = Field(default=None, ge=1)
    handle: str | None = None


class ChatTurn(BaseModel):
    role: Literal["user", "model"]
    text: str = Field(..., min_length=1)


class ProblemSummaryRequest(BaseModel):
    name: str = Field(..., min_length=1)
    contestId: int
    index: str = Field(..., min_length=1)


class AiRecommendationsRequest(BaseModel):
    candidates: list[dict[str, Any]]
    weakTags: list[str] = Field(default_factory=list)
    currentRating: int


class AiHintRequest(BaseModel):
    problemName: str
    contestId: int
    index: str
    tags: list[Any] = Field(default_factory=list)
    rating: int = 800
    userQuery: str = Field(..., min_length=1)
    history: list[ChatTurn] = Field(default_factory=list)
    tutorialContext: str | None = None


class AiContestStrategyRequest(BaseModel):
    handle: str
    contestId: int
    analysis: dict[str, Any]


class AiMentorRequest(BaseModel):
    handle: str
    userMessage: str = Field(..., min_length=1)
    history: list[ChatTurn] = Field(default_factory=list)
    recentContests: list[dict[str, Any]] = Field(default_factory=list)
    recentSubmissions: list[dict[str, Any]] = Field(default_factory=list)
    lifetimeStats: dict[str, Any] = Field(default_factory=dict)
