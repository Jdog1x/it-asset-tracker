from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import get_db
from app.models import Incident, utcnow
from app.routers.assets import get_asset_or_404
from app.schemas import IncidentCreate, IncidentOut, IncidentStatus, IncidentUpdate, Severity

router = APIRouter(prefix="/incidents", tags=["incidents"])

CLOSED_STATES = {"resolved", "closed"}


def _get_or_404(db: Session, incident_id: int) -> Incident:
    incident = db.get(Incident, incident_id)
    if incident is None:
        raise HTTPException(status_code=404, detail="incident not found")
    return incident


def _sync_resolved_at(incident: Incident) -> None:
    """Stamp resolved_at when an incident is resolved; clear it if it's reopened."""
    if incident.status in CLOSED_STATES and incident.resolved_at is None:
        incident.resolved_at = utcnow()
    elif incident.status not in CLOSED_STATES:
        incident.resolved_at = None


@router.get("", response_model=list[IncidentOut])
def list_incidents(
    incident_status: IncidentStatus | None = None,
    severity: Severity | None = None,
    asset_id: int | None = None,
    db: Session = Depends(get_db),
):
    query = select(Incident).order_by(Incident.opened_at.desc())
    if incident_status:
        query = query.where(Incident.status == incident_status)
    if severity:
        query = query.where(Incident.severity == severity)
    if asset_id is not None:
        query = query.where(Incident.asset_id == asset_id)
    return db.scalars(query).all()


@router.post("", response_model=IncidentOut, status_code=status.HTTP_201_CREATED)
def create_incident(payload: IncidentCreate, db: Session = Depends(get_db)):
    if payload.asset_id is not None:
        get_asset_or_404(db, payload.asset_id)
    incident = Incident(**payload.model_dump())
    _sync_resolved_at(incident)
    db.add(incident)
    db.commit()
    db.refresh(incident)
    return incident


@router.get("/{incident_id}", response_model=IncidentOut)
def get_incident(incident_id: int, db: Session = Depends(get_db)):
    return _get_or_404(db, incident_id)


@router.patch("/{incident_id}", response_model=IncidentOut)
def update_incident(incident_id: int, payload: IncidentUpdate, db: Session = Depends(get_db)):
    incident = _get_or_404(db, incident_id)
    changes = payload.model_dump(exclude_unset=True)
    if changes.get("asset_id") is not None:
        get_asset_or_404(db, changes["asset_id"])
    for field, value in changes.items():
        setattr(incident, field, value)
    _sync_resolved_at(incident)
    db.commit()
    db.refresh(incident)
    return incident


@router.delete("/{incident_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_incident(incident_id: int, db: Session = Depends(get_db)):
    incident = _get_or_404(db, incident_id)
    db.delete(incident)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
