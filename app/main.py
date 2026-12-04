from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, HTTPException, Response, status
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app import models
from app.db import Base, engine, get_db
from app.schemas import EntryCreate, EntryOut, EntryUpdate, MediaType, Status


@asynccontextmanager
async def lifespan(app: FastAPI):
    # v1: create tables on startup. Later we'll switch to proper migrations (Alembic).
    Base.metadata.create_all(bind=engine)
    yield


app = FastAPI(title="Jaden's Log API", version="0.1.0", lifespan=lifespan)


@app.get("/health")
def health():
    """Liveness check: is the app running?"""
    return {"status": "ok"}


@app.get("/health/db")
def health_db(db: Session = Depends(get_db)):
    """Readiness check: can the app reach the database?"""
    try:
        db.execute(text("SELECT 1"))
    except Exception:
        raise HTTPException(status_code=503, detail="database unavailable")
    return {"status": "ok", "database": "reachable"}


@app.get("/entries", response_model=list[EntryOut])
def list_entries(
    media_type: MediaType | None = None,
    status_filter: Status | None = None,
    db: Session = Depends(get_db),
):
    query = select(models.Entry).order_by(models.Entry.id)
    if media_type:
        query = query.where(models.Entry.media_type == media_type)
    if status_filter:
        query = query.where(models.Entry.status == status_filter)
    return db.scalars(query).all()


@app.post("/entries", response_model=EntryOut, status_code=status.HTTP_201_CREATED)
def create_entry(payload: EntryCreate, db: Session = Depends(get_db)):
    entry = models.Entry(**payload.model_dump())
    db.add(entry)
    db.commit()
    db.refresh(entry)
    return entry


def _get_or_404(db: Session, entry_id: int) -> models.Entry:
    entry = db.get(models.Entry, entry_id)
    if entry is None:
        raise HTTPException(status_code=404, detail="entry not found")
    return entry


@app.get("/entries/{entry_id}", response_model=EntryOut)
def get_entry(entry_id: int, db: Session = Depends(get_db)):
    return _get_or_404(db, entry_id)


@app.patch("/entries/{entry_id}", response_model=EntryOut)
def update_entry(entry_id: int, payload: EntryUpdate, db: Session = Depends(get_db)):
    entry = _get_or_404(db, entry_id)
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(entry, field, value)
    db.commit()
    db.refresh(entry)
    return entry


@app.delete("/entries/{entry_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_entry(entry_id: int, db: Session = Depends(get_db)):
    entry = _get_or_404(db, entry_id)
    db.delete(entry)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
