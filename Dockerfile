# MultMotTracking (Zhang, Henein, Mahony, Ila, "Robust Ego and Object 6-DoF Motion
# Estimation and Tracking", IROS 2020) - headless CPU replication image.
#
# Ubuntu 18.04; OpenCV 3.4.16 + contrib (optflow, xfeatures2d), Pangolin v0.5
# and OpenGV (static, /usr/local) built from source, then the
# bundled DBoW2/g2o and the MultMotTrack library + rgbd_mmt example.
# The upstream CMake files target macOS (.dylib) and -march=native; the build
# below patches the in-image copies only (.dylib -> .so, no -march=native).
# No GPU is needed (the CUDA SIFT sources are not part of the CMake build).
#
# Build:
#   docker build -t osrr/halajun__multimot_track:demo .
# Run the demo (5 bundled KITTI tracking frames, seq. 0003):
#   docker run --rm osrr/halajun__multimot_track:demo
# Keep the images the tracker would have displayed (segmentation, object
# speed, camera/object trajectories) and the result files:
#   mkdir -p out && docker run --rm -u "$(id -u):$(id -g)" -v "$PWD/out:/out" \
#       -e MMT_OUT_DIR=/out osrr/halajun__multimot_track:demo
# Upstream command (GUI calls are made headless by docker/highgui_shim.cpp,
# loaded with LD_PRELOAD in docker/run_demo.sh):
#   ./Examples/RGB-D/rgbd_mmt Vocabulary/ORBvoc.txt kitti_sample/kitti03.yaml kitti_sample
FROM ubuntu:18.04

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake git ca-certificates pkg-config \
        libeigen3-dev libpng-dev libjpeg-dev zlib1g-dev \
        libglew-dev libgl1-mesa-dev libegl1-mesa-dev libx11-dev \
    && rm -rf /var/lib/apt/lists/*

# OpenCV 3.4 with the contrib modules used here (optflow, xfeatures2d).
# Ubuntu 18.04 ships 3.2, which lacks cv::SOLVEPNP_AP3P (added in 3.3) used by
# Tracking.cc; no GUI backend is built (see docker/highgui_shim.cpp).
ARG OPENCV_VERSION=3.4.16
RUN git clone --depth 1 -b ${OPENCV_VERSION} https://github.com/opencv/opencv.git /opt/opencv \
    && git clone --depth 1 -b ${OPENCV_VERSION} https://github.com/opencv/opencv_contrib.git /opt/opencv_contrib \
    && mkdir /opt/opencv/build && cd /opt/opencv/build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
         -DOPENCV_EXTRA_MODULES_PATH=/opt/opencv_contrib/modules \
         -DBUILD_LIST=core,imgproc,imgcodecs,highgui,features2d,calib3d,flann,video,videoio,photo,objdetect,ml,shape,optflow,ximgproc,xfeatures2d \
         -DWITH_GTK=OFF -DWITH_QT=OFF -DWITH_FFMPEG=OFF -DWITH_GSTREAMER=OFF -DWITH_V4L=OFF \
         -DWITH_CUDA=OFF -DWITH_OPENCL=OFF -DWITH_IPP=OFF -DWITH_TIFF=OFF -DWITH_WEBP=OFF -DWITH_OPENEXR=OFF \
         -DWITH_JASPER=OFF -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF \
         -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF -DBUILD_JAVA=OFF -DOPENCV_GENERATE_PKGCONFIG=ON \
    && make -j3 && make install && ldconfig \
    && rm -rf /opt/opencv /opt/opencv_contrib

# Pangolin v0.5 (the version used with ORB-SLAM2 at the time)
ARG PANGOLIN_COMMIT=7987c9ba6b6c2c46fdcf50baae28bfa4f8352696
RUN git clone https://github.com/stevenlovegrove/Pangolin.git /opt/Pangolin \
    && cd /opt/Pangolin && git checkout ${PANGOLIN_COMMIT} \
    && mkdir build && cd build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release -DBUILD_EXAMPLES=OFF -DBUILD_TESTS=OFF \
    && make -j3 && make install \
    && rm -rf /opt/Pangolin

# OpenGV, installed as /usr/local/lib/libopengv.a (path hard-coded upstream)
ARG OPENGV_COMMIT=91f4b19c73450833a40e463ad3648aae80b3a7f3
RUN git clone https://github.com/laurentkneip/opengv.git /opt/opengv \
    && cd /opt/opengv && git checkout ${OPENGV_COMMIT} \
    && sed -i 's/add_definitions (-march=native)//' CMakeLists.txt \
    && mkdir build && cd build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTS=OFF -DBUILD_PYTHON=OFF \
    && make -j3 && make install \
    && rm -rf /opt/opengv && ldconfig

COPY . /mmt
WORKDIR /mmt

# Third-party libraries, vocabulary, main library and example
# The bundled g2o was edited upstream to include <unordered_map>/<memory> only on
# macOS (tr1 headers elsewhere) while using std::unordered_map/std::shared_ptr:
# force-include the std headers on Linux.
ARG COMPAT_FLAGS="-include unordered_map -include memory"
RUN sed -i 's/-march=native//g' CMakeLists.txt Thirdparty/DBoW2/CMakeLists.txt Thirdparty/g2o/CMakeLists.txt \
    && sed -i 's/\.dylib/.so/g' CMakeLists.txt \
    && sed -i 's#src/flow/image.cpp#src/flow/Image.cpp#' CMakeLists.txt \
    && sed -i 's/find_package(OpenCV 3.4 QUIET)/find_package(OpenCV 3.0 QUIET)/' Thirdparty/DBoW2/CMakeLists.txt \
    && rm -f Thirdparty/DBoW2/lib/*.dylib Thirdparty/g2o/lib/*.dylib \
    && mkdir -p Thirdparty/DBoW2/build && cd Thirdparty/DBoW2/build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j3 \
    && mkdir -p /mmt/Thirdparty/g2o/build && cd /mmt/Thirdparty/g2o/build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release "-DCMAKE_CXX_FLAGS=${COMPAT_FLAGS}" && make -j3 \
    && cd /mmt && tar -xzf Vocabulary/ORBvoc.txt.tar.gz -C Vocabulary \
    && mkdir -p build && cd build \
    && cmake .. -DCMAKE_BUILD_TYPE=Release "-DCMAKE_CXX_FLAGS=${COMPAT_FLAGS}" && make -j3 && cd /mmt \
    && g++ -O2 -std=c++11 -fPIC -shared docker/highgui_shim.cpp -o /usr/local/lib/libhighgui_shim.so \
           -I/usr/local/include -L/usr/local/lib -lopencv_imgcodecs -lopencv_core \
    && chmod +x docker/run_demo.sh

RUN useradd --create-home --shell /bin/bash mmt
USER mmt
CMD ["/mmt/docker/run_demo.sh"]
