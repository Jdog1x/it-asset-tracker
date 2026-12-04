# IT Asset & Incident Tracker

![CI](https://github.com/Jdog1x/it-asset-tracker/actions/workflows/ci.yml/badge.svg)

A REST API for tracking IT equipment (laptops, servers, NAS, network gear, printers) and the incidents raised against them, with an operational metrics endpoint (open incidents by severity, mean time to resolve).

Built as a Cloud/DevOps portfolio project: the app is intentionally small so the focus stays on how it is **containerized, tested, deployed, and operated**.

## Stack

| Layer | Tech |
|---|---|
| API | Python 3.13, FastAPI, Pydantic |
| Database | PostgreSQL 17, SQLAlchemy 2 |
| Local environment | Docker Compose |
| CI | GitHub Actions (tests on every push and PR) |
| Planned | Dockerfile, Terraform on AWS (VPC, ECS/EC2, RDS, S3, IAM), CloudWatch monitoring |

## API overview

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Liveness check |
| GET | `/health/db` | Readiness check (can the app reach the DB?) |
| GET/POST | `/assets` | List (filter by type/status) or create assets |
| GET/PATCH/DELETE | `/assets/{id}` | Read, update, or delete an asset |
| GET | `/assets/{id}/incidents` | Incident history for an asset |
| GET/POST | `/incidents` | List (filter by status/severity/asset) or open incidents |
| GET/PATCH/DELETE | `/incidents/{id}` | Read, update, or delete an incident |
| GET | `/metrics/summary` | KPIs: asset counts, open incidents by severity, MTTR |

Design notes:
- Resolving an incident stamps `resolved_at` automatically; reopening clears it.
- Assets with incident history can't be deleted (409). Retire them instead, so the history is preserved.
- Asset names are unique (e.g. `OFFICE-LT-01`).

Interactive docs are served at `/docs` when the app is running.

## Run it locally

Requirements: Docker Desktop, Python 3.13.

```bash
# 1. Configure secrets (never committed)
cp .env.example .env          # Windows: copy .env.example .env
# edit .env and set POSTGRES_PASSWORD

# 2. Start Postgres
docker compose up -d

# 3. Install and run the API
python -m venv .venv
.venv/bin/pip install -r requirements-dev.txt        # Windows: .venv\Scripts\python -m pip install -r requirements-dev.txt
.venv/bin/uvicorn app.main:app --reload             # Windows: .venv\Scripts\python -m uvicorn app.main:app --reload
```

Open http://localhost:8000/docs.

## Tests

```bash
pytest -v
```

Tests run against a throwaway SQLite database, so they need no running services. The same suite runs in GitHub Actions on every push.

## Roadmap

- [x] API with Postgres, Docker Compose, automated tests
- [x] CI pipeline (GitHub Actions)
- [ ] Dockerfile for the API; CI builds the image
- [ ] Terraform: VPC, compute, RDS, S3, IAM (least privilege)
- [ ] CD: push to `main` deploys to AWS
- [ ] CloudWatch logs, dashboards, and alarms
- [ ] Secrets Manager, automated backups, restore runbook
- [ ] Architecture diagram and cost breakdown
