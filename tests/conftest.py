import os
import tempfile

# Tests use a throwaway SQLite file so they run anywhere (including GitHub Actions)
# without needing Postgres. Must be set before the app is imported.
_tmpdir = tempfile.mkdtemp()
os.environ["DATABASE_URL"] = f"sqlite:///{os.path.join(_tmpdir, 'test.db')}"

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
