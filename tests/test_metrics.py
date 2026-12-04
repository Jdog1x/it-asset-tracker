def test_metrics_empty(client):
    r = client.get("/metrics/summary")
    assert r.status_code == 200
    body = r.json()
    assert body["assets_total"] == 0
    assert body["mean_time_to_resolve_hours"] is None


def test_metrics_counts(client, asset):
    client.post("/assets", json={"name": "OFFICE-LT-02", "asset_type": "laptop", "status": "retired"})
    client.post("/incidents", json={"title": "A", "asset_id": asset["id"], "severity": "high"})
    client.post("/incidents", json={"title": "B", "asset_id": asset["id"], "severity": "high"})
    done = client.post("/incidents", json={"title": "C", "asset_id": asset["id"], "severity": "low"}).json()
    client.patch(f"/incidents/{done['id']}", json={"status": "resolved"})

    body = client.get("/metrics/summary").json()
    assert body["assets_total"] == 2
    assert body["assets_by_status"] == {"active": 1, "retired": 1}
    assert body["incidents_open"] == 2
    assert body["open_incidents_by_severity"] == {"high": 2}
    assert body["incidents_resolved"] == 1
    assert body["mean_time_to_resolve_hours"] is not None
