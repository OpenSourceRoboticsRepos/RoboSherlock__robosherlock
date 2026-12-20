# RoboSherlock (Beetz et al., ICRA 2015): UIMA-based unstructured information processing for robot perception.
# OSRR replication image: ROS Kinetic / Ubuntu 16.04 (the distro tested by upstream CI, .travis.yml),
# catkin workspace with uimacpp_ros, rapidjson_ros, robosherlock_msgs, robosherlock + a small headless
# driver package (docker/rs_replication_demo). CPU only.
#
# Build (from the repo root):
#   docker build --progress=plain --network=host -t osrr/robosherlock__robosherlock:demo .
# Run (starts MongoDB + roscore on port 11458, runs the pipeline on the bundled RGB-D sample frame,
# prints annotators, timings and the JSON object hypotheses, then the upstream gtest suite):
#   docker run --rm --name osrr_robosherlock -e ROS_MASTER_URI=http://localhost:11458 osrr/robosherlock__robosherlock:demo
#   (env: ITERS=<n> iterations, RUN_TESTS=0 to skip the gtests, AE=<engine name>, e.g. AE=demo needs a Kinect)
#   -> "[demo] RESULT: PASS|FAIL"
FROM ros:kinetic-ros-base-xenial

# snapshots.ros.org (the apt source of this EOL ROS base image) answers 403 Forbidden since
# Dec 2026: drop it and use packages.ros.org with the current ROS signing key.
RUN for f in $(grep -rl 'snapshots.ros.org' /etc/apt/sources.list.d/ || true); do rm -f "$f"; done \
    && apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends curl ca-certificates \
    && curl -fsSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
       -o /usr/share/keyrings/ros-archive-keyring.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros/ubuntu xenial main" \
       > /etc/apt/sources.list.d/ros-latest.list \
    && rm -rf /var/lib/apt/lists/*

ARG JOBS=4
ENV DEBIAN_FRONTEND=noninteractive USER=root

# The base image points to snapshots.ros.org (Kinetic is EOL); refresh the expired ROS apt key
RUN apt-get update -o Acquire::AllowInsecureRepositories=true -qq || true; \
    apt-get install -y --allow-unauthenticated --no-install-recommends curl ca-certificates && \
    (curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key | apt-key add - || true) && \
    apt-get update && apt-get install -y --no-install-recommends --allow-unauthenticated \
      build-essential git libxerces-c-dev libapr1-dev libicu-dev openjdk-8-jdk \
      mongodb libyaml-cpp-dev libboost-all-dev swi-prolog-nox libeigen3-dev \
      ros-kinetic-libmongocxx-ros ros-kinetic-pcl-ros ros-kinetic-pcl-conversions ros-kinetic-pcl-msgs \
      ros-kinetic-cv-bridge ros-kinetic-image-transport ros-kinetic-image-geometry ros-kinetic-tf \
      ros-kinetic-tf-conversions ros-kinetic-resource-retriever ros-kinetic-cmake-modules \
      ros-kinetic-actionlib ros-kinetic-actionlib-msgs ros-kinetic-shape-msgs ros-kinetic-visualization-msgs \
      ros-kinetic-std-srvs ros-kinetic-message-filters ros-kinetic-rospy ros-kinetic-roslib \
      ros-kinetic-message-generation ros-kinetic-message-runtime ros-kinetic-geometry-msgs && \
    rm -rf /var/lib/apt/lists/*

ENV APR_HOME=/usr ICU_HOME=/usr XERCES_HOME=/usr JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64

COPY . /ws/src/robosherlock
# rapidjson is a git submodule (not checked out in the clone): fetch the pinned commit
RUN rm -rf /ws/src/robosherlock/rapidjson_ros/include/rapidjson && \
    git clone https://github.com/Tencent/rapidjson.git /ws/src/robosherlock/rapidjson_ros/include/rapidjson && \
    cd /ws/src/robosherlock/rapidjson_ros/include/rapidjson && git checkout -q f54b0e47a08782a6131cc3d60f94d038fa6e0a51 && \
    mv /ws/src/robosherlock/docker/rs_replication_demo /ws/src/rs_replication_demo

# catkin.options adds --coverage flags (CI only) -> plain Release build.
# Some robosherlock libraries (e.g. rs_tracking) include robosherlock_msgs headers without a CMake dependency
# on the message generation target (parallel-build race) -> generate the messages first.
RUN . /opt/ros/kinetic/setup.sh && cd /ws && \
    catkin_make -DCMAKE_BUILD_TYPE=Release -j${JOBS} robosherlock_msgs_generate_messages_cpp && \
    catkin_make -DCMAKE_BUILD_TYPE=Release -j${JOBS} && \
    catkin_make -DCMAKE_BUILD_TYPE=Release -j${JOBS} tests

WORKDIR /ws
CMD ["/ws/src/robosherlock/docker/run_demo.sh"]
