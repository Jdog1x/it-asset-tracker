from collections import Counter
from datetime import timezone

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import get_db
from app.models import Asset, Incident
from app.schemas import MetricsSummary

router = APIRouter(prefix="/metrics", tags=["metrics"])


def _as_utc(dt):
    # SQLite drops timezone info; Postgres keeps it. Normalize both to UTC.
    return dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt


@router.get("/summary", response_model=MetricsSummary)
def summary(db: Session = Depends(get_db)):
    """Operational KPIs: asset counts, open incidents by severity, and MTTR."""
    assets = db.scalars(select(Asset)).all()
    incidents = db.scalars(select(Incident)).all()

    open_incidents = [i for i in incidents if i.resolved_at is None]
    resolved = [i for i in incidents if i.resolved_at is not None]

    mttr = None
    if resolved:
        total_hours = sum(
            (_as_utc(i.resolved_at) - _as_utc(i.opened_at)).total_seconds() / 3600 for i in resolved
        )
        mttr = round(total_hours / len(resolved), 2)

    return MetricsSummary(
        assets_total=len(assets),
        assets_by_status=dict(Counter(a.status for a in assets)),
        assets_by_type=dict(Counter(a.asset_type for a in assets)),
        incidents_open=len(open_incidents),
        open_incidents_by_severity=dict(Counter(i.severity for i in open_incidents)),
        incidents_resolved=len(resolved),
        mean_time_to_resolve_hours=mttr,
    )
