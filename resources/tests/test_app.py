import json
import pytest
from unittest.mock import MagicMock, patch
from flask_app import app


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


@patch("flask_app.s3_client")
def test_storage_health_ok(mock_s3, client):
    mock_s3.list_buckets.return_value = {"Buckets": []}
    response = client.get("/storage/health")
    assert response.status_code == 200
    data = response.get_json()
    assert data["status"] == "healthy"
    assert "storage" in data


@patch("flask_app.s3_client", None)
def test_storage_health_no_client(client):
    response = client.get("/storage/health")
    assert response.status_code == 503
    assert response.get_json()["error"] == "s3_client_not_initialized"


# ---------------------------------------------------------------------
# Upload Data
# ---------------------------------------------------------------------
@patch("flask_app.s3_client")
def test_upload_data_success(mock_s3, client):
    mock_s3.put_object.return_value = {}
    response = client.post("/data", json={"key": "value"})
    assert response.status_code == 201
    data = response.get_json()
    assert "message" in data and data["message"] == "Data uploaded successfully"
    assert data["bucket"] == "analytics-data"


@patch("flask_app.s3_client")
def test_upload_data_no_json(mock_s3, client):
    response = client.post("/data", data="not-json", content_type="text/plain")
    assert response.status_code == 400
    assert "error" in response.get_json()


@patch("flask_app.s3_client", None)
def test_upload_data_no_s3_client(client):
    response = client.post("/data", json={"key": "value"})
    assert response.status_code == 503
    assert "S3 client not initialized" in response.get_json()["error"]


# ---------------------------------------------------------------------
# List Data
# ---------------------------------------------------------------------
@patch("flask_app.s3_client")
def test_list_data_with_files(mock_s3, client):
    mock_s3.list_objects_v2.return_value = {
        "Contents": [
            {"Key": "file1.json", "Size": 123, "LastModified": pytest.datetime_now()}
        ]
    }

    # Patch datetime object for ISO format
    with patch.object(mock_s3.list_objects_v2.return_value["Contents"][0]["LastModified"], "isoformat", return_value="2025-10-11T10:00:00Z"):
        response = client.get("/data")
        assert response.status_code == 200
        data = response.get_json()
        assert "files" in data
        assert data["count"] == 1
        assert data["files"][0]["filename"] == "file1.json"


@patch("flask_app.s3_client", None)
def test_list_data_no_client(client):
    response = client.get("/data")
    assert response.status_code == 503


# ---------------------------------------------------------------------
# Get Data
# ---------------------------------------------------------------------
@patch("flask_app.s3_client")
def test_get_data_success(mock_s3, client):
    mock_response = {
        "Body": MagicMock(read=MagicMock(return_value=json.dumps({"a": 1}).encode("utf-8")))
    }
    mock_s3.get_object.return_value = mock_response
    response = client.get("/data/test.json")
    assert response.status_code == 200
    data = response.get_json()
    assert data["data"] == {"a": 1}


@patch("flask_app.s3_client")
def test_get_data_not_found(mock_s3, client):
    from botocore.exceptions import ClientError
    error = ClientError({"Error": {"Code": "NoSuchKey"}}, "get_object")
    mock_s3.get_object.side_effect = error

    response = client.get("/data/missing.json")
    assert response.status_code == 404
    assert response.get_json()["error"] == "File not found"


@patch("flask_app.s3_client", None)
def test_get_data_no_client(client):
    response = client.get("/data/test.json")
    assert response.status_code == 503


# ---------------------------------------------------------------------
# Delete Data
# ---------------------------------------------------------------------
@patch("flask_app.s3_client")
def test_delete_data_success(mock_s3, client):
    mock_s3.delete_object.return_value = {}
    response = client.delete("/data/sample.json")
    assert response.status_code == 200
    data = response.get_json()
    assert "File deleted successfully" in data["message"]


@patch("flask_app.s3_client", None)
def test_delete_data_no_client(client):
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
