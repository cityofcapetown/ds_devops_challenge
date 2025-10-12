"""
Data Analytics Hub - S3 Data Service
A simple Flask application that interacts with Minio S3 storage
"""

import os
import sys
import json
import logging
from datetime import datetime
from flask import Flask, jsonify, request, Response
import boto3
from botocore.config import Config
from botocore.exceptions import ClientError

# Logging Configuration
def setup_logging():
    """
    Configure logging for both Flask dev server and Gunicorn.
    This ensures logs are visible in both environments.
    """
    # Get log level from environment (default: INFO)
    log_level_name = os.getenv('LOG_LEVEL', 'INFO').upper()
    log_level = getattr(logging, log_level_name, logging.INFO)
    
    # Create formatter
    formatter = logging.Formatter(
        fmt='%(asctime)s [%(process)d] [%(levelname)s] %(name)s: %(message)s',
        datefmt='%Y-%m-%d %H:%M:%S %z'
    )
    
    # Configure root logger
    root_logger = logging.getLogger()
    root_logger.setLevel(log_level)
    
    # Remove existing handlers to avoid duplicates
    root_logger.handlers.clear()
    
    # Console handler for stdout (INFO and above)
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(logging.INFO)
    console_handler.setFormatter(formatter)
    
    # Error handler for stderr (WARNING and above)
    error_handler = logging.StreamHandler(sys.stderr)
    error_handler.setLevel(logging.WARNING)
    error_handler.setFormatter(formatter)
    
    root_logger.addHandler(console_handler)
    root_logger.addHandler(error_handler)
    
    # Set log levels for noisy libraries
    logging.getLogger('boto3').setLevel(logging.WARNING)
    logging.getLogger('botocore').setLevel(logging.WARNING)
    logging.getLogger('urllib3').setLevel(logging.WARNING)
    logging.getLogger('s3transfer').setLevel(logging.WARNING)
    
    return logging.getLogger(__name__)

# Initialize logging
logger = setup_logging()

# Flask Application Setup
app = Flask(__name__)

# Configure Flask's logger to use our logging setup
app.logger.handlers = []
for handler in logging.getLogger().handlers:
    app.logger.addHandler(handler)
app.logger.setLevel(logging.INFO)

# Configuration from environment variables
MINIO_ENDPOINT = os.getenv('MINIO_ENDPOINT', 'minio:9000')
MINIO_ACCESS_KEY = os.getenv('MINIO_ROOT_USER', 'minioadmin')
MINIO_SECRET_KEY = os.getenv('MINIO_ROOT_PASSWORD', 'minioadmin')
BUCKET_NAME = os.getenv('BUCKET_NAME', 'analytics-data')

# Performance tuning
MAX_POOL_CONNECTIONS = int(os.getenv('MAX_POOL_CONNECTIONS', '50'))
CONNECT_TIMEOUT = int(os.getenv('S3_CONNECT_TIMEOUT', '5'))
READ_TIMEOUT = int(os.getenv('S3_READ_TIMEOUT', '30'))

# Global S3 client - created once and reused
# FIX: This eliminates the inefficiency of creating a new client per request
s3_client = None

# S3 Client Configuration
def create_s3_client():
    """
    Create S3 client with performance configs.
    Called ONCE at startup, not on every request.
    """
    logger.info(f"Creating S3 client for endpoint: {MINIO_ENDPOINT}")
    
    boto_config = Config(
        max_pool_connections=MAX_POOL_CONNECTIONS,
        connect_timeout=CONNECT_TIMEOUT,
        read_timeout=READ_TIMEOUT,
        retries={
            'max_attempts': 3, # Intelligent retry with backoff
            'mode': 'adaptive'
        }
    )
    
    try:
        client = boto3.client(
            's3',
            endpoint_url=f'http://{MINIO_ENDPOINT}',
            aws_access_key_id=MINIO_ACCESS_KEY,
            aws_secret_access_key=MINIO_SECRET_KEY,
            region_name='us-east-1',
            config=boto_config
        )
        logger.info("S3 client created successfully")
        return client
    except Exception as e:
        logger.error(f"Failed to create S3 client: {e}", exc_info=True)
        raise

def ensure_bucket_exists():
    """Ensure the analytics bucket exists"""
    global s3_client
    
    try:
        logger.info(f"Checking if bucket '{BUCKET_NAME}' exists...")
        s3_client.head_bucket(Bucket=BUCKET_NAME)
        logger.info(f"Bucket '{BUCKET_NAME}' exists")
    except ClientError as e:
        error_code = e.response.get('Error', {}).get('Code', 'Unknown')
        if error_code == '404':
            logger.info(f"Bucket '{BUCKET_NAME}' not found, creating...")
            try:
                s3_client.create_bucket(Bucket=BUCKET_NAME)
                logger.info(f"Successfully created bucket: {BUCKET_NAME}")
            except Exception as create_error:
                logger.error(f"Failed to create bucket: {create_error}", exc_info=True)
                raise
        else:
            logger.error(f"Error checking bucket: {e}", exc_info=True)
            raise
    except Exception as e:
        logger.error(f"Unexpected error ensuring bucket exists: {e}", exc_info=True)
        raise

# Request/Response Logging Middleware
@app.before_request
def log_request():
    """Log incoming requests"""
    logger.info(f"Request: {request.method} {request.path} from {request.remote_addr}")
    if request.method in ['POST', 'PUT', 'PATCH']:
        # Log request size but not content (could contain sensitive data)
        content_length = request.content_length or 0
        logger.debug(f"Request body size: {content_length} bytes")

@app.after_request
def log_response(response):
    """Log outgoing responses"""
    logger.info(f"Response: {request.method} {request.path} - Status: {response.status_code}")
    return response

@app.errorhandler(Exception)
def handle_exception(e):
    """Global exception handler - logs all unhandled exceptions"""
    logger.error(f"Unhandled exception: {e}", exc_info=True)
    return jsonify({
        'error': 'Internal server error',
        'message': str(e)
    }), 500

# Health Check Endpoints
@app.route('/health', methods=['GET'])
def health_check():
    """Health check endpoint"""
    logger.debug("Health check requested")
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.utcnow().isoformat(),
        'service': 'data-analytics-service'
    }), 200


@app.route('/storage/health', methods=['GET'])
def storage_health():
    """Check if we can connect to Minio"""
    try:
        logger.debug("Storage health check requested")
        s3_client.list_buckets()
        logger.debug("Storage health check passed")
        return jsonify({
            'status': 'healthy',
            'storage': 'connected',
            'endpoint': MINIO_ENDPOINT
        }), 200
    except Exception as e:
        logger.error(f"Storage health check failed: {e}", exc_info=True)
        return jsonify({
            'status': 'unhealthy',
            'storage': 'disconnected',
            'error': str(e)
        }), 503

# Data Management Endpoints
@app.route('/data', methods=['POST'])
def upload_data():
    """Upload data to S3 storage"""
    try:
        # Prevents Flask from throwing 415 Error for missing headers
        data = request.get_json(silent=True)
        
        if not data:
            logger.warning("Upload attempted with no data")
            return jsonify({'error': 'No data provided'}), 400
        
        # Generate a unique filename
        timestamp = datetime.utcnow().strftime('%Y%m%d_%H%M%S')
        filename = f'data_{timestamp}.json'
        
        logger.info(f"Uploading data to S3: {filename}")
        
        # Upload to S3
        json_data = json.dumps(data)
        s3_client.put_object(
            Bucket=BUCKET_NAME,
            Key=filename,
            Body=json_data,
            ContentType='application/json'
        )
        
        logger.info(f"Successfully uploaded: {filename} ({len(json_data)} bytes)")
        
        return jsonify({
            'message': 'Data uploaded successfully',
            'filename': filename,
            'bucket': BUCKET_NAME
        }), 201
        
    except Exception as e:
        logger.error(f"Upload failed: {e}", exc_info=True)
        return jsonify({'error': str(e)}), 500


@app.route('/data', methods=['GET'])
def list_data():
    """List all data files in S3 storage"""
    try:
        logger.info("Listing data files from S3")
        response = s3_client.list_objects_v2(Bucket=BUCKET_NAME)
        
        files = []
        if 'Contents' in response:
            for obj in response['Contents']:
                files.append({
                    'filename': obj['Key'],
                    'size': obj['Size'],
                    'last_modified': obj['LastModified'].isoformat()
                })
        
        logger.info(f"Found {len(files)} files in bucket")
        
        return jsonify({
            'bucket': BUCKET_NAME,
            'count': len(files),
            'files': files
        }), 200
        
    except Exception as e:
        logger.error(f"List operation failed: {e}", exc_info=True)
        return jsonify({'error': str(e)}), 500


@app.route('/data/<filename>', methods=['GET'])
def get_data(filename):
    """Retrieve a specific data file from S3 storage"""
    try:
        logger.info(f"Retrieving file: {filename}")
        response = s3_client.get_object(Bucket=BUCKET_NAME, Key=filename)
        data = json.loads(response['Body'].read().decode('utf-8'))
        
        logger.info(f"Successfully retrieved: {filename}")
        
        return jsonify({
            'filename': filename,
            'data': data
        }), 200
        
    except ClientError as e:
        error_code = e.response.get('Error', {}).get('Code', 'Unknown')
        if error_code == 'NoSuchKey':
            logger.warning(f"File not found: {filename}")
            return jsonify({'error': 'File not found'}), 404
        logger.error(f"S3 error retrieving {filename}: {e}", exc_info=True)
        return jsonify({'error': str(e)}), 500
    except json.JSONDecodeError as e:
        logger.error(f"Invalid JSON in file {filename}: {e}", exc_info=True)
        return jsonify({'error': 'Invalid JSON data in file'}), 500
    except Exception as e:
        logger.error(f"Retrieve operation failed for {filename}: {e}", exc_info=True)
        return jsonify({'error': str(e)}), 500


@app.route('/data/<filename>', methods=['DELETE'])
def delete_data(filename):
    """Delete a specific data file from S3 storage"""
    try:
        logger.info(f"Deleting file: {filename}")
        s3_client.delete_object(Bucket=BUCKET_NAME, Key=filename)
        logger.info(f"Successfully deleted: {filename}")
        
        return jsonify({
            'message': 'File deleted successfully',
            'filename': filename
        }), 200
        
    except Exception as e:
        logger.error(f"Delete operation failed for {filename}: {e}", exc_info=True)
        return jsonify({'error': str(e)}), 500


@app.route('/', methods=['GET'])
def index():
    """Root endpoint with API information"""
    logger.debug("Root endpoint accessed")
    return jsonify({
        'service': 'Data Analytics Hub - S3 Data Service',
        'version': '1.0.0',
        'endpoints': {
            'health': '/health',
            'storage_health': '/storage/health',
            'upload_data': 'POST /data',
            'list_data': 'GET /data',
            'get_data': 'GET /data/<filename>',
            'delete_data': 'DELETE /data/<filename>'
        }
    }), 200

# Application Initialization
def initialize_app():
    """Initialize the application components"""
    global s3_client
    
    logger.info("=" * 70)
    logger.info("Starting Data Analytics Hub - S3 Data Service")
    logger.info("=" * 70)
    logger.info(f"Environment: {'Gunicorn' if __name__ != '__main__' else 'Flask dev server'}")
    logger.info(f"Minio Endpoint: {MINIO_ENDPOINT}")
    logger.info(f"Bucket Name: {BUCKET_NAME}")
    logger.info(f"Max Pool Connections: {MAX_POOL_CONNECTIONS}")
    logger.info(f"Connect Timeout: {CONNECT_TIMEOUT}s")
    logger.info(f"Read Timeout: {READ_TIMEOUT}s")
    logger.info("=" * 70)
    
    try:
        # Initialize S3 client
        s3_client = create_s3_client()
        
        # Ensure bucket exists
        ensure_bucket_exists()
        
        logger.info("Application initialized successfully")
        return True
    except Exception as e:
        logger.error(f"Failed to initialize application: {e}", exc_info=True)
        logger.warning("Application starting with errors - some functionality may not work")
        return False

# Application Entry Points
if __name__ == '__main__':
    # Running with Flask development server
    logger.info("Starting Flask development server...")
    initialize_app()
    app.run(host='0.0.0.0', port=8000, debug=False)
else:
    # Running under Gunicorn or other WSGI server
    logger.info("Initializing for WSGI server (Gunicorn)...")
    initialize_app()