def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_health_db(client):
    r = client.get("/health/db")
    assert r.status_code == 200


def test_create_get_update_delete(client):
    r = client.post("/entries", json={"title": "Hollow Knight", "media_type": "game", "status": "completed", "rating": 10})
    assert r.status_code == 201
    entry = r.json()
    entry_id = entry["id"]
    assert entry["title"] == "Hollow Knight"

    r = client.get(f"/entries/{entry_id}")
    assert r.status_code == 200

    r = client.patch(f"/entries/{entry_id}", json={"rating": 9})
    assert r.status_code == 200
    assert r.json()["rating"] == 9

    r = client.delete(f"/entries/{entry_id}")
    assert r.status_code == 204
    assert client.get(f"/entries/{entry_id}").status_code == 404


def test_filter_by_media_type(client):
    client.post("/entries", json={"title": "Dune", "media_type": "book"})
    client.post("/entries", json={"title": "Celeste", "media_type": "game"})
    r = client.get("/entries", params={"media_type": "book"})
    assert r.status_code == 200
    assert all(e["media_type"] == "book" for e in r.json())


def test_rejects_bad_rating(client):
    r = client.post("/entries", json={"title": "X", "media_type": "game", "rating": 11})
    assert r.status_code == 422


def test_rejects_unknown_media_type(client):
    r = client.post("/entries", json={"title": "X", "media_type": "podcast"})
    assert r.status_code == 422
