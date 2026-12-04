def test_create_and_get_asset(client):
    r = client.post("/assets", json={"name": "OFFICE-LT-01", "asset_type": "laptop", "assigned_to": "Reception"})
    assert r.status_code == 201
    asset = r.json()
    assert asset["status"] == "active"

    r = client.get(f"/assets/{asset['id']}")
    assert r.status_code == 200
    assert r.json()["name"] == "OFFICE-LT-01"


def test_duplicate_name_rejected(client, asset):
    r = client.post("/assets", json={"name": asset["name"], "asset_type": "server"})
    assert r.status_code == 409


def test_filter_assets_by_type(client, asset):
    client.post("/assets", json={"name": "OFFICE-PR-01", "asset_type": "printer"})
    r = client.get("/assets", params={"asset_type": "printer"})
    assert r.status_code == 200
    assert [a["asset_type"] for a in r.json()] == ["printer"]


def test_update_asset_status(client, asset):
    r = client.patch(f"/assets/{asset['id']}", json={"status": "maintenance"})
    assert r.status_code == 200
    assert r.json()["status"] == "maintenance"


def test_rejects_unknown_asset_type(client):
    r = client.post("/assets", json={"name": "X", "asset_type": "toaster"})
    assert r.status_code == 422


def test_delete_asset_without_incidents(client, asset):
    assert client.delete(f"/assets/{asset['id']}").status_code == 204
    assert client.get(f"/assets/{asset['id']}").status_code == 404


def test_cannot_delete_asset_with_incident_history(client, asset):
    client.post("/incidents", json={"title": "Disk warning", "asset_id": asset["id"]})
    r = client.delete(f"/assets/{asset['id']}")
    assert r.status_code == 409
