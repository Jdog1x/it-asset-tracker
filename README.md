# IT Asset & Incident Tracker

![CI](https://github.com/Jdog1x/it-asset-tracker/actions/workflows/ci.yml/badge.svg)

A REST API for tracking IT equipment (laptops, servers, NAS, network gear, printers) and the incidents raised against them, with an operational metrics endpoint (open incidents by severity, mean time to resolve).

Built as a Cloud/DevOps portfolio project: the app is intentionally small so the focus stays on how it is **containerized, tested, deployed, and operated**.

## Stack

| Layer | Tech |
|---|---|
| API | Python 3.13, FastAPI, Pydantic |
| Database | PostgreSQL 17, SQLAlchemy 2 |
| Container | Dockerfile (python:3.13-slim, non-root user, health check) |
| Local environment | Docker Compose (API + Postgres) |
| CI | GitHub Actions: tests on SQLite and PostgreSQL 17, Docker image build + health smoke test |
| Planned | Terraform on AWS (VPC, ECS/EC2, RDS, S3, IAM), CloudWatch monitoring |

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

## Run with Docker

Requirements: Docker Desktop.

```bash
cp .env.example .env          # Windows: copy .env.example .env
# edit .env and set POSTGRES_PASSWORD

docker compose up -d --build
```

This starts Postgres and the API; the API waits until the database is healthy. Open http://localhost:8000/docs.

Check status with `docker compose ps` (both containers should show `healthy`). Stop with `docker compose down` (add `-v` to also delete the database volume).

## Run it locally (for development)


Requirements: Docker Desktop, Python 3.13. Runs the API on your machine with hot reload; Postgres still runs in Docker.

```bash
# 1. Configure secrets (never committed)
cp .env.example .env          # Windows: copy .env.example .env
# edit .env and set POSTGRES_PASSWORD

# 2. Start only Postgres
docker compose up -d db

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

By default tests run against a throwaway SQLite database, so they need no running services. Set `DATABASE_URL` to run them against Postgres instead. **Warning:** the tests drop all tables, so never point it at a database you care about.

In GitHub Actions the suite runs twice on every push and PR: once on SQLite and once on a real PostgreSQL 17 service container. If both pass, CI builds the Docker image, starts it against Postgres, and fails unless `/health` and `/health/db` return 200.

## Roadmap

- [x] API with Postgres, Docker Compose, automated tests
- [x] CI pipeline (GitHub Actions)
- [x] Dockerfile for the API; CI builds the image
- [x] Tests run against real Postgres in CI
- [ ] Terraform: VPC, compute, RDS, S3, IAM (least privilege)
- [ ] CD: push to `main` deploys to AWS
- [ ] CloudWatch logs, dashboards, and alarms
- [ ] Secrets Manager, automated backups, restore runbook
- [ ] Architecture diagram and cost breakdown
