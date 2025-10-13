"""
Unit tests for Data Analytics Hub - S3 Data Service
"""

import unittest
from unittest.mock import Mock, patch, MagicMock
import json
from datetime import datetime
from botocore.exceptions import ClientError

from flask_app import app, init_s3_client, get_s3_client, ensure_bucket_exists


class TestFlaskApp(unittest.TestCase):
    """Test cases for Flask application"""

    def setUp(self):
        """Set up test client and mock S3"""
        self.app = app
        self.app.config['TESTING'] = True
        self.client = self.app.test_client()
        
        # Clear any existing S3 client
        with self.app.app_context():
            self.app.config['S3_CLIENT'] = None
        
        # Reset bucket initialization flag
        if hasattr(app, '_bucket_initialized'):
            delattr(app, '_bucket_initialized')

    def tearDown(self):
        """Clean up after tests"""
        with self.app.app_context():
            self.app.config['S3_CLIENT'] = None
        if hasattr(app, '_bucket_initialized'):
            delattr(app, '_bucket_initialized')


class TestHealthEndpoints(TestFlaskApp):
    """Test health check endpoints"""

    def test_health_check_returns_200(self):
        """Test that health check endpoint returns 200"""
        response = self.client.get('/health')
        self.assertEqual(response.status_code, 200)
        
        data = json.loads(response.data)
        self.assertEqual(data['status'], 'healthy')
        self.assertEqual(data['service'], 'data-analytics-service')
        self.assertIn('timestamp', data)

    @patch('flask_app.get_s3_client')
    def test_storage_health_connected(self, mock_get_client):
        """Test storage health when Minio is connected"""
        mock_s3 = Mock()
        mock_s3.list_buckets.return_value = {'Buckets': []}
        mock_get_client.return_value = mock_s3

        response = self.client.get('/storage/health')
        self.assertEqual(response.status_code, 200)
        
        data = json.loads(response.data)
        self.assertEqual(data['status'], 'healthy')
        self.assertEqual(data['storage'], 'connected')

    @patch('flask_app.get_s3_client')
    def test_storage_health_disconnected(self, mock_get_client):
        """Test storage health when Minio is disconnected"""
        mock_s3 = Mock()
        mock_s3.list_buckets.side_effect = Exception("Connection failed")
        mock_get_client.return_value = mock_s3

        response = self.client.get('/storage/health')
        self.assertEqual(response.status_code, 503)
        
        data = json.loads(response.data)
        self.assertEqual(data['status'], 'unhealthy')
        self.assertEqual(data['storage'], 'disconnected')


class TestRootEndpoint(TestFlaskApp):
    """Test root endpoint"""

    def test_index_returns_api_info(self):
        """Test that root endpoint returns API information"""
        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)
        
        data = json.loads(response.data)
        self.assertEqual(data['service'], 'Data Analytics Hub - S3 Data Service')
        self.assertEqual(data['version'], '1.0.0')
        self.assertIn('endpoints', data)


if __name__ == '__main__':
    unittest.main()
