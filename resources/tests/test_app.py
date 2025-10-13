import json
import pytest
from unittest.mock import MagicMock, patch
from flask_app import app, get_s3_client


@pytest.fixture
def client():
    app.config["TESTING"] = True
    with app.test_client() as client:
        yield client


# ---------------------------------------------------------------------
# Health Checks
# ---------------------------------------------------------------------
def test_health_endpoint(client):
    response = client.get("/health")
    assert response.status_code == 200
    data = response.get_json()
    assert data["status"] == "healthy"
    assert "timestamp" in data


@patch("flask_app.get_s3_client")
def test_storage_health_ok(mock_get_client, client):
    mock_client = MagicMock()
    mock_client.list_buckets.return_value = {"Buckets": []}
    mock_get_client.return_value = mock_client

    response = client.get("/storage/health")
    assert response.status_code == 200
    data = response.get_json()
    assert data["status"] == "healthy"
    assert data["storage"] == "connected"


@patch("flask_app.get_s3_client")
def test_storage_health_fail(mock_get_client, client):
    mock_get_client.side_effect = RuntimeError("S3 client not initialized")
    response = client.get("/storage/health")
    assert response.status_code == 503
    assert "S3 client not initialized" in response.get_json()["error"]


# ---------------------------------------------------------------------
# Upload Data
# ---------------------------------------------------------------------
@patch("flask_app.get_s3_client")
def test_upload_data_success(mock_get_client, client):
    mock_client = MagicMock()
    mock_client.put_object.return_value = {}
    mock_get_client.return_value = mock_client

    response = client.post("/data", json={"key": "value"})
    assert response.status_code == 201
    data = response.get_json()
    assert "Data uploaded" in data["message"]
    assert data["bucket"] == "analytics-data"


@patch("flask_app.get_s3_client")
def test_upload_data_no_client(mock_get_client, client):
    mock_get_client.side_effect = RuntimeError("S3 client not initialized")
    response = client.post("/data", json={"key": "value"})
    assert response.status_code == 503
    assert "S3 client not initialized" in response.get_json()["error"]


# ---------------------------------------------------------------------
# List Data
# ---------------------------------------------------------------------
@patch("flask_app.get_s3_client")
def test_list_data_success(mock_get_client, client):
    mock_client = MagicMock()
    mock_client.list_objects_v2.return_value = {
        "Contents": [{"Key": "file.json", "Size": 10, "LastModified": MagicMock(isoformat=lambda: "2025-01-01T00:00:00")}]
    }
    mock_get_client.return_value = mock_client

    response = client.get("/data")
    assert response.status_code == 200
    data = response.get_json()
    assert data["count"] == 1
    assert data["files"][0]["filename"] == "file.json"


@patch("flask_app.get_s3_client")
def test_list_data_no_client(mock_get_client, client):
    mock_get_client.side_effect = RuntimeError("S3 client not initialized")
    response = client.get("/data")
    assert response.status_code == 503


# ---------------------------------------------------------------------
# Get Data
# ---------------------------------------------------------------------
@patch("flask_app.get_s3_client")
def test_get_data_success(mock_get_client, client):
    mock_client = MagicMock()
    mock_client.get_object.return_value = {
        "Body": MagicMock(read=MagicMock(return_value=json.dumps({"a": 1}).encode("utf-8")))
    }
    mock_get_client.return_value = mock_client

    response = client.get("/data/test.json")
    assert response.status_code == 200
    data = response.get_json()
    assert data["data"] == {"a": 1}


@patch("flask_app.get_s3_client")
def test_get_data_not_found(mock_get_client, client):
    from botocore.exceptions import ClientError
    mock_client = MagicMock()
    error = ClientError({"Error": {"Code": "NoSuchKey"}}, "get_object")
    mock_client.get_object.side_effect = error
    mock_get_client.return_value = mock_client

    response = client.get("/data/missing.json")
    assert response.status_code == 404
    assert response.get_json()["error"] == "File not found"


@patch("flask_app.get_s3_client")
def test_get_data_no_client(mock_get_client, client):
    mock_get_client.side_effect = RuntimeError("S3 client not initialized")
    response = client.get("/data/test.json")
    assert response.status_code == 503


# ---------------------------------------------------------------------
# Delete Data
# ---------------------------------------------------------------------
@patch("flask_app.get_s3_client")
def test_delete_data_success(mock_get_client, client):
    mock_client = MagicMock()
    mock_client.delete_object.return_value = {}
    mock_get_client.return_value = mock_client

    response = client.delete("/data/sample.json")
    assert response.status_code == 200
    data = response.get_json()
    assert "File deleted successfully" in data["message"]


@patch("flask_app.get_s3_client")
def test_delete_data_no_client(mock_get_client, client):
    mock_get_client.side_effect = RuntimeError("S3 client not initialized")
    response = client.delete("/data/file.json")
    assert response.status_code == 503


# ---------------------------------------------------------------------
# Root Endpoint
# ---------------------------------------------------------------------
def test_index_route(client):
    response = client.get("/")
    assert response.status_code == 200
    data = response.get_json()
    assert "service" in data
    assert "endpoints" in data
