import sys
import os
import pytest
import json
from unittest.mock import MagicMock, patch

# --- Add the app directory to Python's import path ---
sys.path.append(os.path.abspath(os.path.join(os.path.dirname(__file__), '..')))

# --- Import the Flask app and init function correctly ---
from flask_app import app, initialize_app


@pytest.fixture
def client():
    """Provide a Flask test client"""
    app.testing = True
    return app.test_client()


# --- Initialization Tests ---
def test_initialize_app_success(monkeypatch):
    """Ensure app initializes successfully when S3 works"""
    monkeypatch.setattr('flask_app.create_s3_client', lambda: MagicMock())
    monkeypatch.setattr('flask_app.ensure_bucket_exists', lambda: True)

    assert initialize_app() is True


def test_initialize_app_failure(monkeypatch):
    """Ensure app returns False if initialization fails"""
    def raise_error():
        raise Exception("Boom!")
    monkeypatch.setattr('flask_app.create_s3_client', raise_error)

    assert initialize_app() is False


# --- Health Routes ---
def test_health_endpoint(client):
    """Ensure /health endpoint returns OK"""
    resp = client.get('/health')
    assert resp.status_code == 200
    data = json.loads(resp.data)
    assert data['status'] == 'healthy'


@patch('flask_app.s3_client')
def test_storage_health_ok(mock_s3, client):
    """Ensure /storage/health returns 200 when S3 works"""
    mock_s3.list_buckets.return_value = {}
    resp = client.get('/storage/health')
    assert resp.status_code == 200
    data = json.loads(resp.data)
    assert data['storage'] == 'connected'


@patch('flask_app.s3_client')
def test_storage_health_fail(mock_s3, client):
    """Ensure /storage/health returns 503 on S3 failure"""
    mock_s3.list_buckets.side_effect = Exception("S3 not reachable")
    resp = client.get('/storage/health')
    assert resp.status_code == 503
    data = json.loads(resp.data)
    assert data['status'] == 'unhealthy'


# --- Data Upload ---
@patch('flask_app.s3_client')
def test_upload_data_success(mock_s3, client):
    """Ensure POST /data uploads JSON successfully"""
    mock_s3.put_object.return_value = {}
    payload = {"foo": "bar"}

    resp = client.post('/data', json=payload)
    assert resp.status_code == 201
    data = json.loads(resp.data)
    assert data['message'] == 'Data uploaded successfully'


@patch('flask_app.s3_client')
def test_upload_data_no_payload(mock_s3, client):
    """Ensure POST /data fails with no data"""
    resp = client.post('/data')
    assert resp.status_code == 400
    data = json.loads(resp.data)
    assert 'No data provided' in data['error']


# --- Data Listing ---
@patch('flask_app.s3_client')
def test_list_data_empty(mock_s3, client):
    """Ensure GET /data returns empty list"""
    mock_s3.list_objects_v2.return_value = {}
    resp = client.get('/data')
    assert resp.status_code == 200
    data = json.loads(resp.data)
    assert data['count'] == 0
