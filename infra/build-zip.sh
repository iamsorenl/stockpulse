#!/usr/bin/env bash
# Builds build/stockpulse.zip, the Lambda package: Python deps, the backend and
# the built frontend. Needs Python 3.12 and an existing frontend/dist.
# Usage: infra/build-zip.sh [python3.12 binary]
set -euo pipefail
cd "$(dirname "$0")/.."
PY=${1:-python3.12}
OUT=build/package

[ -f frontend/dist/index.html ] || { echo "run 'npm run build' in frontend/ first" >&2; exit 1; }
"$PY" -c 'import sys; assert sys.version_info[:2] == (3, 12), "needs Python 3.12, same as the Lambda runtime"'

rm -rf "$OUT" build/stockpulse.zip
mkdir -p "$OUT/backend" "$OUT/frontend"

# Linux ARM wheels, whatever machine this runs on.
"$PY" -m pip install --quiet --no-compile --target "$OUT/deps" \
  --platform manylinux2014_aarch64 --platform manylinux_2_28_aarch64 \
  --python-version 3.12 --only-binary=:all: -r backend/requirements.txt

# The Lambda runtime ships boto3; the pandas and numpy test suites are never imported.
rm -rf "$OUT"/deps/{boto3,botocore,s3transfer}* "$OUT/deps/bin"
find "$OUT/deps/pandas" "$OUT/deps/numpy" -type d -name tests -prune -exec rm -rf {} +

cp -R backend/app "$OUT/backend/app"
cp -R frontend/dist "$OUT/frontend/dist"
install -m 755 infra/run.sh "$OUT/run.sh"

# Lambda's code folder is read-only, so without compiled files every cold start
# would recompile pandas. unchecked-hash: zip timestamps can't invalidate them.
find "$OUT/backend" -name __pycache__ -type d -prune -exec rm -rf {} +
"$PY" -m compileall -q -j 0 --invalidation-mode unchecked-hash "$OUT/deps" "$OUT/backend"

# Lambda rejects packages over 250 MB unzipped, layers included.
MB=$(find "$OUT" -type f -exec cat {} + | wc -c | awk '{printf "%d", $1 / 1048576}')
[ "$MB" -le 235 ] || { echo "package is $MB MB unzipped, too close to Lambda's 250 MB limit" >&2; exit 1; }
(cd "$OUT" && zip -qr ../stockpulse.zip .)
echo "build/stockpulse.zip: $MB MB unzipped"
