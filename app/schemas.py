from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

AssetType = Literal["laptop", "desktop", "server", "nas", "network", "printer", "other"]
AssetStatus = Literal["active", "maintenance", "retired"]
Severity = Literal["low", "medium", "high", "critical"]
IncidentStatus = Literal["open", "in_progress", "resolved", "closed"]


# ---------- Assets ----------
class AssetCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100, examples=["OFFICE-LT-01"])
    asset_type: AssetType
    status: AssetStatus = "active"
    location: str | None = Field(default=None, max_length=100)
    assigned_to: str | None = Field(default=None, max_length=100)
    ip_address: str | None = Field(default=None, max_length=45)
    notes: str | None = None


class AssetUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=100)
    asset_type: AssetType | None = None
    status: AssetStatus | None = None
    location: str | None = Field(default=None, max_length=100)
    assigned_to: str | None = Field(default=None, max_length=100)
    ip_address: str | None = Field(default=None, max_length=45)
    notes: str | None = None


class AssetOut(AssetCreate):
    model_config = ConfigDict(from_attributes=True)

    id: int
    created_at: datetime
    updated_at: datetime


# ---------- Incidents ----------
class IncidentCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200, examples=["NAS not reachable from workstations"])
    asset_id: int | None = None
    description: str | None = None
    severity: Severity = "medium"
    status: IncidentStatus = "open"


class IncidentUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)
    asset_id: int | None = None
    description: str | None = None
    severity: Severity | None = None
    status: IncidentStatus | None = None


class IncidentOut(IncidentCreate):
    model_config = ConfigDict(from_attributes=True)

    id: int
    opened_at: datetime
    resolved_at: datetime | None
    updated_at: datetime


# ---------- Metrics ----------
class MetricsSummary(BaseModel):
    assets_total: int
    assets_by_status: dict[str, int]
    assets_by_type: dict[str, int]
    incidents_open: int
    open_incidents_by_severity: dict[str, int]
    incidents_resolved: int
    mean_time_to_resolve_hours: float | None
