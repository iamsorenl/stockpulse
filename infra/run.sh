#!/bin/bash
# Lambda handler: the Web Adapter layer runs this, then forwards requests to port 8080.
cd /var/task/backend
export PYTHONPATH=/var/task/deps
exec python -m uvicorn app.main:app --host 0.0.0.0 --port 8080
