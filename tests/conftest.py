import os
import tempfile

# If DATABASE_URL is already set (e.g. CI's Postgres job), tests use that database.
# Otherwise fall back to a throwaway SQLite file so they run anywhere with no services.
# Must be set before the app is imported.
_tmpdir = tempfile.mkdtemp()
os.environ.setdefault("DATABASE_URL", f"sqlite:///{os.path.join(_tmpdir, 'test.db')}")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.db import Base, engine  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture()
def client():
    # Fresh, empty database for every test
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as c:
        yield c


@pytest.fixture()
def asset(client):
    r = client.post("/assets", json={"name": "TEST-SRV-01", "asset_type": "server", "location": "Server room"})
    assert r.status_code == 201
    return r.json()
