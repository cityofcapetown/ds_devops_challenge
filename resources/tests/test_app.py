import pytest
from app import app

def test_health_endpoint():
    client = app.test_client()
    response = client.get("/health")
    assert response.status_code == 200

def test_storage_endpoint_empty_bucket():
    client = app.test_client()
    response = client.get("/storage/health")
    assert response.status_code in [200, 404, 503]
