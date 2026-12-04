def test_create_incident_for_asset(client, asset):
    r = client.post("/incidents", json={"title": "NAS unreachable", "asset_id": asset["id"], "severity": "high"})
    assert r.status_code == 201
    inc = r.json()
    assert inc["status"] == "open"
    assert inc["resolved_at"] is None

    r = client.get(f"/assets/{asset['id']}/incidents")
    assert [i["id"] for i in r.json()] == [inc["id"]]


def test_incident_for_missing_asset_rejected(client):
    r = client.post("/incidents", json={"title": "Ghost", "asset_id": 999})
    assert r.status_code == 404


def test_resolving_sets_resolved_at_and_reopening_clears_it(client, asset):
    inc = client.post("/incidents", json={"title": "Printer jam", "asset_id": asset["id"]}).json()

    r = client.patch(f"/incidents/{inc['id']}", json={"status": "resolved"})
    assert r.json()["resolved_at"] is not None

    r = client.patch(f"/incidents/{inc['id']}", json={"status": "open"})
    assert r.json()["resolved_at"] is None


def test_filter_incidents_by_severity(client, asset):
    client.post("/incidents", json={"title": "Low thing", "severity": "low"})
    client.post("/incidents", json={"title": "Big thing", "severity": "critical"})
    r = client.get("/incidents", params={"severity": "critical"})
    assert [i["title"] for i in r.json()] == ["Big thing"]


def test_rejects_bad_severity(client):
    r = client.post("/incidents", json={"title": "X", "severity": "apocalyptic"})
    assert r.status_code == 422
