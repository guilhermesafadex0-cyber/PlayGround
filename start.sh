#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

run_timed() {
  echo "[timing] $*"
  /usr/bin/time -p "$@"
}

PORT="${PORT:-3000}"
DIST_DIR="$PROJECT_DIR/dist"
WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

run_timed mkdir -p "$DIST_DIR" "$WEB_DIR"
run_timed cp index.html "$DIST_DIR/index.html"
run_timed mkdir -p "$DIST_DIR/src"
run_timed cp src/style.css "$DIST_DIR/src/style.css"
run_timed cp src/main.js "$DIST_DIR/src/main.js"

cat > "$WEB_DIR/deployment-output.json" <<EOF
{"project":"$PROJECT_DIR","directory":"$DIST_DIR"}
EOF

echo "[timing] deployment-output.json"
/usr/bin/time -p cat "$WEB_DIR/deployment-output.json"

echo "[timing] static server on port $PORT"
exec /usr/bin/time -p python3 -m http.server "$PORT" --directory "$DIST_DIR" --bind 0.0.0.0
