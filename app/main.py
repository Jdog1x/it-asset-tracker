from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, HTTPException
from sqlalchemy import text
from sqlalchemy.orm import Session

from app import models  # noqa: F401  (registers tables with SQLAlchemy)
from app.db import Base, engine, get_db
from app.routers import assets, incidents, metrics


@asynccontextmanager
async def lifespan(app: FastAPI):
    # v1: create tables on startup. Later: proper migrations with Alembic.
    Base.metadata.create_all(bind=engine)
    yield


app = FastAPI(
    title="IT Asset & Incident Tracker",
    description="Track IT assets and the incidents raised against them, with operational metrics.",
    version="0.2.0",
    lifespan=lifespan,
)

app.include_router(assets.router)
app.include_router(incidents.router)
app.include_router(metrics.router)


@app.get("/health", tags=["health"])
def health():
    """Liveness check: is the app running?"""
    return {"status": "ok"}


@app.get("/health/db", tags=["health"])
def health_db(db: Session = Depends(get_db)):
    """Readiness check: can the app reach the database?"""
    try:
        db.execute(text("SELECT 1"))
    except Exception:
        raise HTTPException(status_code=503, detail="database unavailable")
    return {"status": "ok", "database": "reachable"}
