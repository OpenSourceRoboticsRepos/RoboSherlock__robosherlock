#!/bin/bash
# Headless RoboSherlock demo (OSRR replication). Starts MongoDB + a private roscore, runs the
# perception pipeline on the bundled RGB-D sample with rs_demo, then (unless RUN_TESTS=0) the upstream
# gtest suite robosherlock-test (u_test pipeline). Prints "[demo] RESULT: PASS|FAIL".
set -u
source /ws/devel/setup.bash
export ROS_MASTER_URI=${ROS_MASTER_URI:-http://localhost:11458}
PORT=$(echo "$ROS_MASTER_URI" | sed 's#.*:\([0-9]*\).*#\1#')
ITERS=${ITERS:-5}
mkdir -p /tmp/mongo && mongod --dbpath /tmp/mongo --bind_ip 127.0.0.1 --nounixsocket --quiet --fork --logpath /tmp/mongod.log >/dev/null
roscore -p "$PORT" >/tmp/roscore.log 2>&1 &
for i in $(seq 1 30); do rosparam list >/dev/null 2>&1 && break; sleep 1; done

echo "[demo] === pipeline on bundled sample frame (robosherlock/samples), ${ITERS} iterations ==="
rosrun rs_replication_demo rs_demo ${AE:-replication_demo} "$ITERS" 2>&1 | tee /tmp/demo.log
DEMO=${PIPESTATUS[0]}
echo "[demo] per-annotator times (last iteration, ms):"
sed 's/\x1b\[[0-9;]*m//g' /tmp/demo.log | grep -E "\)\[(process|processWithLock)\][0-9.]+ ms" | tail -n 12 \
  | sed -E 's/.*: ([A-Za-z0-9]+)\.cpp\([0-9]+\)\[[A-Za-z]+\]([0-9.]+) ms.*/[demo]   \1 \2/'
echo "[demo] object hypotheses (last iteration):"
grep "^\[demo\] cluster" /tmp/demo.log | python -c '
import sys, json
for line in sys.stdin:
    k, js = line.split(": ", 1); d = json.loads(js)
    g = d.get("rs.annotation.Geometry", [{}])[0].get("boundingBox", {}).get("rs.pcl.BoundingBox3D", {})
    sz = [a["size"] for a in d.get("rs.annotation.SemanticSize", [])]
    sh = sorted(set(a["shape"] for a in d.get("rs.annotation.Shape", [])))
    seg = "from image segmentation" if "rs.annotation.Segment" in d else "from point-cloud clustering"
    bb = "bbox %.3fx%.3fx%.3f m" % (g["width"], g["depth"], g["height"]) if g else "no bbox"
    print("[demo]   %s: %s, %s, size=%s, shape=%s" % (k.split()[-1], seg, bb, ",".join(sz) or "-", ",".join(sh) or "-"))
' || true

TEST=0
if [ "${RUN_TESTS:-1}" = 1 ]; then
  echo "[demo] === upstream gtest suite (robosherlock-test, u_test engine) ==="
  T=$(find /ws/devel -name robosherlock-test -type f | head -1)
  (cd /ws && timeout 900 "$T" --gtest_output=xml:/tmp/rs_test.xml 2>&1) | grep -E "^\[ *(RUN|OK|FAILED|PASSED|==========|-----) *\]|tests? ran|FAILED|Failure" | tail -n 80
  TEST=$(python -c "import xml.etree.ElementTree as E;r=E.parse('/tmp/rs_test.xml').getroot();print(int(r.get('failures'))+int(r.get('errors')))" 2>/dev/null || echo 99)
  echo "[demo] gtest failures+errors: $TEST"
fi
echo "[demo] stored scenes in MongoDB (ReplicationScenes.cas): $(mongo --quiet ReplicationScenes --eval 'db.cas.count()' 2>/dev/null)"
kill %1 2>/dev/null; mongod --dbpath /tmp/mongo --shutdown >/dev/null 2>&1
if [ "$DEMO" = 0 ] && [ "$TEST" = 0 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
[ "$DEMO" = 0 ] && [ "$TEST" = 0 ]
