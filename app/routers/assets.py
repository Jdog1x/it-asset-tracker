from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import get_db
from app.models import Asset, Incident
from app.schemas import AssetCreate, AssetOut, AssetStatus, AssetType, AssetUpdate, IncidentOut

router = APIRouter(prefix="/assets", tags=["assets"])


def get_asset_or_404(db: Session, asset_id: int) -> Asset:
    asset = db.get(Asset, asset_id)
    if asset is None:
        raise HTTPException(status_code=404, detail="asset not found")
    return asset


def _ensure_unique_name(db: Session, name: str, exclude_id: int | None = None) -> None:
    query = select(Asset).where(Asset.name == name)
    existing = db.scalars(query).first()
    if existing and existing.id != exclude_id:
        raise HTTPException(status_code=409, detail=f"an asset named '{name}' already exists")


@router.get("", response_model=list[AssetOut])
def list_assets(
    asset_type: AssetType | None = None,
    asset_status: AssetStatus | None = None,
    db: Session = Depends(get_db),
):
    query = select(Asset).order_by(Asset.name)
    if asset_type:
        query = query.where(Asset.asset_type == asset_type)
    if asset_status:
        query = query.where(Asset.status == asset_status)
    return db.scalars(query).all()


@router.post("", response_model=AssetOut, status_code=status.HTTP_201_CREATED)
def create_asset(payload: AssetCreate, db: Session = Depends(get_db)):
    _ensure_unique_name(db, payload.name)
    asset = Asset(**payload.model_dump())
    db.add(asset)
    db.commit()
    db.refresh(asset)
    return asset


@router.get("/{asset_id}", response_model=AssetOut)
def get_asset(asset_id: int, db: Session = Depends(get_db)):
    return get_asset_or_404(db, asset_id)


@router.patch("/{asset_id}", response_model=AssetOut)
def update_asset(asset_id: int, payload: AssetUpdate, db: Session = Depends(get_db)):
    asset = get_asset_or_404(db, asset_id)
    changes = payload.model_dump(exclude_unset=True)
    if "name" in changes:
        _ensure_unique_name(db, changes["name"], exclude_id=asset_id)
    for field, value in changes.items():
        setattr(asset, field, value)
    db.commit()
    db.refresh(asset)
    return asset


@router.delete("/{asset_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_asset(asset_id: int, db: Session = Depends(get_db)):
    asset = get_asset_or_404(db, asset_id)
    has_incidents = db.scalars(select(Incident.id).where(Incident.asset_id == asset_id)).first()
    if has_incidents:
        # Protect incident history: retire the asset instead of deleting it.
        raise HTTPException(
            status_code=409,
            detail="asset has incident history; set its status to 'retired' instead of deleting",
        )
    db.delete(asset)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/{asset_id}/incidents", response_model=list[IncidentOut])
def list_asset_incidents(asset_id: int, db: Session = Depends(get_db)):
    get_asset_or_404(db, asset_id)
    query = select(Incident).where(Incident.asset_id == asset_id).order_by(Incident.opened_at.desc())
    return db.scalars(query).all()
