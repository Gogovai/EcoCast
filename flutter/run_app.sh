#!/bin/bash
PORT=8090
LOCK=/tmp/ecocast-run.lock
[ -f "$LOCK" ] && PID=$(cat "$LOCK") && kill -0 "$PID" 2>/dev/null && { echo "ALREADY_RUNNING $PID"; exit 0; }
nohup flutter run -d chrome --web-port=$PORT --host-bind=0.0.0.0 >/tmp/ecocast-run.log 2>&1 &
FLPID=$!
echo "$FLPID" > "$LOCK"
echo "LAUNCHED $FLPID"
