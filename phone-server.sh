#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
frontend_root="$repo_root/alert-buddy-tech-main"
python="$repo_root/.venv/bin/python"

if [[ ! -x "$python" ]]; then
  echo "Python virtualenv is missing; create .venv and install requirements-android.txt first." >&2
  exit 1
fi

if [[ ! -d "$frontend_root/node_modules" ]]; then
  echo "Frontend dependencies are missing; run npm ci in alert-buddy-tech-main first." >&2
  exit 1
fi

export CAMERA_TOKEN="${CAMERA_TOKEN:-local-dev-camera-token}"
export SOS_LOCAL_DEV=true
export SOS_LOCAL_DB_PATH="$repo_root/backend/local_alertas.sqlite3"
export MODO_TESTE=true
export ALLOWED_ORIGINS="http://localhost:5173,http://127.0.0.1:5173"
export VITE_API_URL="http://127.0.0.1:8001"
export VITE_LOCAL_API_MODE=true

"$python" -m uvicorn backend.app:app --host 0.0.0.0 --port 8001 &
api_pid=$!

(
  cd "$frontend_root"
  npm run dev -- --host 0.0.0.0 --port 5173
) &
frontend_pid=$!

cleanup() {
  kill "$api_pid" "$frontend_pid" 2>/dev/null || true
  wait "$api_pid" "$frontend_pid" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "Painel local: http://127.0.0.1:5173/central"
echo "API local:    http://127.0.0.1:8001/docs"
echo "Token local:  $CAMERA_TOKEN"
wait -n "$api_pid" "$frontend_pid"
