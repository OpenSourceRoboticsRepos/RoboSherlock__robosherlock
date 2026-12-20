# CLAUDE.md

## What this is
RoboSherlock (Beetz, Balint-Benczedi et al., "RoboSherlock: Unstructured information management for robot
perception", ICRA 2015): a ROS 1 perception framework built on Apache UIMA C++. A camera frame (RGB-D) is
stored in a CAS (Common Analysis Structure); a pipeline ("analysis engine", AE) of *annotators* (experts)
adds segmentations (planes, point-cloud clusters, image regions), merges them into object hypotheses and
annotates them (geometry, colour, shape, features, ...). Results can be queried as JSON object designators
and stored in MongoDB (scenes can be replayed).

Repo layout (catkin metapackage-like checkout, v1.0.0, 2019, Kinetic/Melodic):
- `uimacpp_ros/`: vendored Apache UIMA C++ (needs Xerces-C, APR, ICU, JNI headers)
- `rapidjson_ros/`: rapidjson as a git submodule (`include/rapidjson`, pinned f54b0e4)
- `robosherlock_msgs/`: ROS msgs/srvs/actions for query answering
- `robosherlock/`: the framework. `src/{core,flowcontrol,io,segmentation,annotation,detection,filter,recognition,tracking,queryanswering,utils}`,
  annotator descriptors in `descriptors/annotators/**.yaml`, AEs in `descriptors/analysis_engines/*.yaml`
  (`demo.yaml` needs a Kinect topic, `u_test.yaml` is used by the gtests), camera configs in `config/*.ini`,
  one sample RGB-D frame in `samples/` (rgb/depth PNG + viewpoint).
- Executables: `run` (RSProcessManager, ROS services, query answering), `runAAE` (loop a fixed flow),
  test `robosherlock-test` (gtest, uses `u_test` + MongoDB).

## Build
Ubuntu 16.04 + ROS Kinetic (upstream CI) in a catkin workspace: `catkin_make` (Release; `catkin.options`
only adds coverage flags). System deps: libxerces-c-dev libapr1-dev libicu-dev openjdk-8-jdk (JNI+AWT
headers), mongodb, ros-kinetic-libmongocxx-ros, swi-prolog, yaml-cpp, PCL/OpenCV via ros-kinetic-pcl-ros/cv-bridge.
Env: APR_HOME=ICU_HOME=XERCES_HOME=/usr. `USER` must be set (nodes use it in their name).

## Run
`roslaunch robosherlock rs.launch ae:=demo` with a Kinect / bag, or `rosrun robosherlock runAAE _ae:=<engine>`.
Annotators/AEs are found via ROS package paths of robosherlock and packages depending on it.

## Docker (OSRR replication)
- `Dockerfile` (root): ros:kinetic-ros-base-xenial, refreshed ROS key, clones rapidjson at the submodule
  commit, builds the workspace + tests. `.dockerignore` drops `.git`.
- `docker/rs_replication_demo/`: small catkin package (depends on robosherlock) with
  `descriptors/analysis_engines/replication_demo.yaml` (DataLoader on `samples/`, planes + PCL/image
  segmentation, ClusterMerger, geometry/colour/shape annotators, StorageWriter) and `rs_demo` (runs the AE
  N times, prints timings, cluster counts and JSON object descriptions).
- `docker/run_demo.sh` (default CMD): mongod + roscore (port from ROS_MASTER_URI), rs_demo, then the
  upstream gtest suite; prints `[demo] RESULT: PASS|FAIL`.
```
docker build --progress=plain --network=host -t osrr/robosherlock__robosherlock:demo .
docker run --rm --name osrr_robosherlock -e ROS_MASTER_URI=http://localhost:11458 osrr/robosherlock__robosherlock:demo
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/robosherlock__robosherlock:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/robosherlock__robosherlock:demo osrr/robosherlock__robosherlock:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
