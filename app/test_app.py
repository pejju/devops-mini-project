import pytest

from app import app, tasks


@pytest.fixture
def client():
    tasks.clear()
    app.config["TESTING"] = True
    with app.test_client() as c:
        yield c


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.get_json() == {"status": "ok"}


def test_create_and_list_tasks(client):
    r = client.post("/tasks", json={"title": "write report"})
    assert r.status_code == 201
    assert r.get_json()["id"] == 1
    assert client.get("/tasks").get_json() == [{"id": 1, "title": "write report"}]


def test_create_task_requires_title(client):
    assert client.post("/tasks", json={}).status_code == 400


def test_metrics_exposed(client):
    client.get("/health")
    body = client.get("/metrics").get_data(as_text=True)
    assert "app_requests_total" in body
    assert "app_request_latency_seconds" in body
