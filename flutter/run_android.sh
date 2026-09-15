#!/bin/bash
# Launch EcoCast on the connected Android device, logging to /tmp/ecocast-android.log
cd "$(dirname "$0")"
nohup flutter run -d RF8Y9112CGF --no-pub > /tmp/ecocast-android.log 2>&1 &
echo "launched pid $!"