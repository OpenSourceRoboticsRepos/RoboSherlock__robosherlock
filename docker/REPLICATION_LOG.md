---
venue: ICRA
year: 2015
repo: RoboSherlock__robosherlock
url: https://github.com/RoboSherlock/robosherlock
commit: a33b8a7
paper: "RoboSherlock: Unstructured information processing for robot perception"
languages: C++, C/C++ (vendored UIMA C++), Python
ros: ROS 1 Kinetic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, .dockerignore, docker/run_demo.sh, docker/rs_replication_demo/ (package.xml, CMakeLists.txt, src/rs_demo.cpp, descriptors/analysis_engines/replication_demo.yaml)
base_image: ros:kinetic-ros-base-xenial
gpu_required: "no"
data: bundled (one RGB-D Kinect frame in robosherlock/samples)
demo: headless UIMA pipeline (planes, PCL + image segmentation, ClusterMerger, geometry/colour/shape annotators, MongoDB StorageWriter) on the bundled RGB-D frame, 5 iterations, plus the upstream gtest suite (40 tests)
run_command: docker build --progress=plain --network=host -t osrr/robosherlock__robosherlock:demo . && docker run --rm --name osrr_robosherlock -e ROS_MASTER_URI=http://localhost:11458 osrr/robosherlock__robosherlock:demo
result: success
result_detail: "12-annotator AE on sample frame: 1 plane, 6 object hypotheses (3 PCL clusters + 3 image segments, size/shape annotated), ~1.4 s/frame on CPU (1.06 s PrimitiveShapeAnnotator); upstream gtest 40/40 passed; scene stored in MongoDB"
fixes: rapidjson submodule not checked out -> cloned at pinned f54b0e4; expired ROS key (Kinetic snapshots); openjdk-8-jdk (not -headless) for JNI AWT headers; robosherlock_msgs generated first (missing CMake dependency -> parallel build race in rs_tracking); coverage flags of catkin.options dropped; USER env set; demo driver exits with _exit to avoid ld.so dl-close assertion at plugin unload
image_size: 2.76 GB
build_minutes: 13 (catkin step 9 min, -j4, on a busy host)
work_minutes: 75
date: "2026-12-06"
---

## Summary
RoboSherlock (v1.0.0, 2019 code of the ICRA 2015 framework) builds on ROS Kinetic / Ubuntu 16.04 with its
vendored UIMA C++ and runs headless on CPU. A small driver package runs a paper-style perception pipeline
(segmentation "experts" + merge + annotators, the unstructured-information-management idea of the paper)
on the RGB-D sample frame bundled in the repo: 1 supporting plane and 6 object hypotheses, each annotated
with a 3D bounding box, semantic size and primitive shape, JSON object descriptions produced by the
ObjectDesignatorFactory and the scene stored in MongoDB. The upstream gtest suite (40 tests over the
`u_test` engine, query interface, SWI-Prolog interface, parallel pipeline planner) passes completely.

## Repository
- `uimacpp_ros/` (Apache UIMA C++, needs Xerces-C, APR, ICU, JNI), `rapidjson_ros/` (submodule),
  `robosherlock_msgs/`, `robosherlock/` (framework: core, flowcontrol, io, segmentation, annotation,
  detection, recognition, tracking, queryanswering; YAML annotator/AE descriptors; one sample frame).
- Supported distros: Kinetic and Melodic (ChangeLog "unifying melodic and kinetic builds"); CI (`.travis.yml`)
  uses Kinetic/xenial with `ros-kinetic-libmongocxx-ros` and runs `catkin_make run_tests_robosherlock` with
  roscore + MongoDB. Kinetic chosen to match CI.
- The documented demo (`roslaunch robosherlock rs.launch ae:=demo`) needs a live Kinect / bag on
  `/kinect_head` topics; no bag is bundled and the website download links are gone, so the bundled
  DataLoader sample (used by the unit tests) is the input instead.

## Steps
1. Read README (points to the project web page), ChangeLog, `.travis.yml`, CMake files, AEs and tests.
   Submodule `rapidjson_ros/include/rapidjson` is not checked out in the clone -> the Dockerfile clones
   Tencent/rapidjson at the pinned commit f54b0e4.
2. Base `ros:kinetic-ros-base-xenial` (apt points to snapshots.ros.org, all needed ros-kinetic-* packages
   incl. libmongocxx-ros available); ROS key refreshed. Dependencies installed explicitly (no rosdep).
3. Build 1: `Could NOT find JNI (missing: JAVA_AWT_INCLUDE_PATH)` in uimacpp_ros -> openjdk-8-jdk instead of
   -headless.
4. Build 2: `PCLParticleTrackingAnnotator.cpp: fatal error: robosherlock_msgs/RSObjectDescriptions.h: No such file`
   (rs_tracking has no dependency on the message generation target) -> `catkin_make robosherlock_msgs_generate_messages_cpp`
   before the full build. `catkin.options` (coverage flags for CI) not used; Release build.
5. Build 3 succeeded (incl. `catkin_make tests`). Added `docker/rs_replication_demo` (catkin package depending on
   robosherlock so its `descriptors/analysis_engines/replication_demo.yaml` is found by RoboSherlock's AE search):
   `rs_demo` loads the AE, runs `processOnce()` N times and prints planes, object hypotheses and the JSON object
   designators. `docker/run_demo.sh` starts mongod + roscore (port 11458), runs rs_demo, summarises per-annotator
   times and hypotheses, then runs `robosherlock-test`.
6. First run: pipeline fine, gtests 40/40, but rs_demo exited non-zero with
   `Inconsistency detected by ld.so: dl-close.c: 811: _dl_close: Assertion 'map->l_init_called' failed!` while
   unloading annotator plugins at shutdown -> driver now flushes and `_exit()`s after printing the result.
   Fixed the timing-summary regex; rebuilt and re-ran (below). Removed `-l` load limit from catkin_make
   (on the loaded host it serialised the build).

## Result
```
[demo] annotators (12): CollectionReader ImagePreprocessor PointCloudFilter NormalEstimator PlaneAnnotator PointCloudClusterExtractor ImageSegmentationAnnotator ClusterMerger Cluster3DGeometryAnnotator ClusterColorHistogramCalculator PrimitiveShapeAnnotator StorageWriter
[demo] iteration 1: pipeline 1687.53 ms, planes 1, object hypotheses (clusters) 6
[demo] iteration 2: pipeline 1421.47 ms, planes 1, object hypotheses (clusters) 6
[demo] iteration 3: pipeline 1446.51 ms, planes 1, object hypotheses (clusters) 6
[demo] iteration 4: pipeline 1393 ms, planes 1, object hypotheses (clusters) 6
[demo] iteration 5: pipeline 1439.69 ms, planes 1, object hypotheses (clusters) 6
[demo] RESULT: PASS (6 object hypotheses)
[demo] per-annotator times (last iteration, ms):
[demo]   CollectionReader 8.9805
[demo]   ImagePreprocessor 27.3719
[demo]   PointCloudFilter 16.4753
[demo]   NormalEstimator 50.2958
[demo]   PlaneAnnotator 148.338
[demo]   PointCloudClusterExtractor 55.7485
[demo]   ImageSegmentationAnnotator 37.9484
[demo]   ClusterMerger 4.02912
[demo]   Cluster3DGeometryAnnotator 12.858
[demo]   ClusterColorHistogramCalculator 2.71438
[demo]   PrimitiveShapeAnnotator 1055.64
[demo]   StorageWriter 17.8672
[demo] object hypotheses (last iteration):
[demo]   0: from point-cloud clustering, bbox 0.095x0.204x0.077 m, size=medium, shape=round
[demo]   1: from point-cloud clustering, bbox 0.156x0.176x0.077 m, size=medium, shape=box
[demo]   2: from point-cloud clustering, bbox 0.169x0.053x0.119 m, size=small, shape=round
[demo]   3: from image segmentation, bbox 0.193x0.032x0.053 m, size=small, shape=flat,round
[demo]   4: from image segmentation, bbox 0.328x0.115x0.258 m, size=large, shape=round
[demo]   5: from image segmentation, bbox 0.220x0.042x0.110 m, size=small, shape=flat,round
[demo] === upstream gtest suite (robosherlock-test, u_test engine) ===
[==========] 40 tests from 12 test cases ran. (11410 ms total)
[  PASSED  ] 40 tests.
[demo] gtest failures+errors: 0
[demo] stored scenes in MongoDB (ReplicationScenes.cas): 1
[demo] RESULT: PASS
```
(PointCloudClusterExtractor log: "Found 3 good clusters!", ClusterMerger: "Scene has 6 clusters".) Whole container
run: ~26 s. Full JSON descriptions (incl. colour histograms, poses, segment moments) are printed as
`[demo] cluster k: {...}` lines.

## How to reproduce
```
git clone --recurse-submodules -b osrr-replication https://github.com/OpenSourceRoboticsRepos/RoboSherlock__robosherlock.git
cd RoboSherlock__robosherlock
docker build --progress=plain --network=host -t osrr/robosherlock__robosherlock:demo .
docker run --rm --name osrr_robosherlock -e ROS_MASTER_URI=http://localhost:11458 osrr/robosherlock__robosherlock:demo
# options: -e ITERS=10, -e RUN_TESTS=0, -e AE=u_test
```
Build log: /data/ecervera/replication_scratch/RoboSherlock__robosherlock/build3.log, run log: run_final.log.

## Limitations / notes
- Only one sample frame is bundled; the Kinect demo AE (`demo.yaml`) and the bag/MongoDB scene datasets from
  the project web page were not used (no data available offline). The paper's evaluation (object recognition
  accuracy with knowledge-based reasoning on PR2 scenes) is not reproduced; this checks that the framework,
  its annotators, JSON query output, MongoDB storage and the test suite work.
- Knowledge-based parts (rosprolog/KnowRob, pracmln MLN inference, Caffe annotators) are optional and not
  built (not found); SWI-Prolog query parts are exercised by the gtests.
- PrimitiveShapeAnnotator dominates the runtime (~1.05 s of ~1.4 s per frame on a heavily loaded host, CPU only).
- No GPU used or needed.

## Maintenance (2026-12-20)

- The GHCR image build (GitHub Actions, osrr-docker.yml) failed at the first `apt-get update`: the base image's ROS apt source, http://snapshots.ros.org/kinetic/final/ubuntu, now answers 403 Forbidden. The Dockerfile now removes that source right after `FROM` and uses http://packages.ros.org/ros/ubuntu (xenial) with the current ROS signing key (ros/rosdistro `ros.key`). Nothing else changed; the result above is unchanged.
- CI result: GitHub Actions run 50677755338 succeeded; image pushed to ghcr.io/opensourceroboticsrepos/robosherlock__robosherlock:demo.
