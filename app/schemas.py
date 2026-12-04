from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

MediaType = Literal["game", "book", "show", "anime", "movie"]
Status = Literal["backlog", "in_progress", "completed", "dropped"]


class EntryCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    media_type: MediaType
    status: Status = "backlog"
    rating: int | None = Field(default=None, ge=1, le=10)
    notes: str | None = None


class EntryUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)
    media_type: MediaType | None = None
    status: Status | None = None
    rating: int | None = Field(default=None, ge=1, le=10)
    notes: str | None = None


class EntryOut(EntryCreate):
    model_config = ConfigDict(from_attributes=True)

    id: int
    created_at: datetime
    updated_at: datetime
