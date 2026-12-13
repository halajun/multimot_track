---
venue: IROS
year: 2020
repo: halajun__multimot_track
url: https://github.com/halajun/multimot_track
commit: be042ad
paper: Robust Ego and Object 6-DoF Motion Estimation and Tracking
languages: C++, CUDA (unused)
ros: none
upstream_docker: none
replication_files: Dockerfile, docker/run_demo.sh, docker/highgui_shim.cpp
base_image: ubuntu:18.04
gpu_required: "no"
data: bundled (kitti_sample, 5 frames of KITTI tracking seq. 0003 with flow, masks and ground truth)
demo: rgbd_mmt (the paper's multi-motion tracker) on the bundled KITTI sample, headless, printing camera RPE and object pose/speed errors vs ground truth
run_command: docker build -t osrr/halajun__multimot_track:demo . && docker run --rm --cpus=3 osrr/halajun__multimot_track:demo
result: partial
result_detail: "5/5 frames tracked; camera RPE t 4.6-5.4 % (R 0.03-0.07 deg/m), car speed 50.7-58.3 km/h est. vs 52.9-57.3 km/h GT (speed error 1.9-11.5 %, object RPE t 5.2-16.1 %); 16 result images; RESULT: PASS"
fixes: OpenCV 3.4.16 + contrib built from source (apt 3.2 lacks SOLVEPNP_AP3P); .dylib -> .so and image.cpp -> Image.cpp in the in-image CMake copy (macOS-only build); DBoW2 OpenCV 3.4 -> 3.0 requirement; -include unordered_map/memory for the bundled g2o (std headers only included on macOS); -march=native removed; CMake 3.10 syntax for Pangolin/OpenGV; LD_PRELOAD HighGUI shim (imshow -> PNG, waitKey(0) no-op); sample sequence trimmed to the 5 existing frames (object_pose frame 11 overflowed a vector -> segfault)
image_size: 842 MB
build_minutes: 10
work_minutes: 60
date: "2026-12-13"
---

## Summary

MultMotTracking is the code of Zhang, Henein, Mahony and Ila, "Robust Ego and Object 6-DoF Motion Estimation and
Tracking" (IROS 2020, arXiv 2007.13993): an ORB-SLAM2-based multi-motion visual odometry that, from RGB-D frames,
dense optical flow and instance masks, estimates the camera motion and the SE(3) motion and speed of each moving
object. The repository targets macOS only; it was made to build on Ubuntu 18.04 in Docker (CPU only) and its own
example (`rgbd_mmt` on the bundled `kitti_sample`) now runs headless and self-terminating, printing the camera
and object errors against KITTI ground truth for every frame, followed by `[demo] RESULT: PASS`.

**Paper identification.** The index had no title/URL/DOI. The README's BibTeX entry cites
"Robust Ego and Object 6-DoF Motion Estimation and Tracking", Zhang, Henein, Mahony, Ila, IROS 2020, pp. 5017-5023,
with a link to arXiv 2007.13993; the README calls the code "a multi-motion visual odometry system for dynamic
environments" and refers to VDO-SLAM as its extension. The venue/year of the index (IROS 2020) matches, so the
identification is confident.

## Repository

- HEAD `be042ad` ("Update README.md"); single commit in the clone. GPLv3, derived from ORB-SLAM2.
- `src/`, `include/` (modified ORB-SLAM2: `Tracking.cc` ~5.3k lines with motion segmentation, object tracking,
  error evaluation; `Optimizer.cc` ~4.1k lines with the joint pose/flow optimisation), bundled `Thirdparty/DBoW2`,
  `Thirdparty/g2o` (with prebuilt macOS `.dylib`s), `Vocabulary/ORBvoc.txt.tar.gz`, `kitti_sample/`.
- Dependencies: OpenCV 3 with contrib (`optflow` for `.flo` reading, `xfeatures2d` header), Eigen3, Pangolin
  (linked, viewer thread commented out), OpenGV (hard-coded `/usr/local/lib/libopengv.a`).
- `src/cudasift/*.cu` (CUDA SIFT) and `src/gco/` are not part of the CMake build; the GPU is never needed.
  The GPU was not used (all runs with `-e NVIDIA_VISIBLE_DEVICES=void`), so no nvidia-smi check was required.
- No upstream Dockerfile, no ROS.

## Steps

1. Read README, `build.sh`, `CMakeLists.txt`, `Examples/RGB-D/rgbd_tum.cc`. The example opens OpenCV windows and
   calls `cv::waitKey(0)` after every frame (Tracking.cc lines 395, 878), i.e. needs a display and key presses.
   Wrote `docker/highgui_shim.cpp`, an `LD_PRELOAD` library overriding `cv::namedWindow`, `cv::waitKey` (returns
   immediately) and `cv::imshow` (saves PNGs to `$MMT_OUT_DIR`), so no X server is needed.
2. First Dockerfile: ubuntu:18.04, apt OpenCV 3.2 + contrib, Pangolin v0.5 and OpenGV from source.
   - `cmake -S/-B`, `cmake --install` not in CMake 3.10 -> classic `mkdir build && cmake ..`.
   - DBoW2: `OpenCV > 2.4.3 not found` (it asks `find_package(OpenCV 3.4)`) -> in-image sed to 3.0.
   - g2o: `'unordered_map' in namespace 'std' does not name a template type` (headers include `<unordered_map>`/
     `<memory>` only under `__APPLE__`, `<tr1/...>` otherwise) -> `-DCMAKE_CXX_FLAGS="-include unordered_map -include memory"`.
   - `Cannot find source file: src/flow/image.cpp` (file is `Image.cpp`; macOS FS is case-insensitive) -> sed.
   - Linking `.dylib` paths -> sed `.dylib` -> `.so`; `-march=native` removed everywhere (also in OpenGV) for a
     portable, consistent Eigen alignment.
   - `Tracking.cc: error: 'SOLVEPNP_AP3P' is not a member of 'cv'` (added in OpenCV 3.3) -> build OpenCV 3.4.16 +
     contrib from source (module list core..xfeatures2d, no GUI backend); a first try lacked `photo`
     (`opencv/cv.h: fatal error: opencv2/photo/photo_c.h`) -> added photo, objdetect, ml, shape.
3. First run: immediate `Segmentation fault` with no output. Cause: `kitti_sample/times.txt` lists 11 timestamps
   and `object_pose.txt` has rows for frames 0-11, but only 5 frames of image/depth/flow/semantic exist;
   `vObjPoseID` is sized from `times.txt` (11) and indexed with frame id 11 -> out of bounds. `docker/run_demo.sh`
   now builds a consistent view of the sequence in the output dir (symlinked data folders, first N=5 lines of
   `times.txt`/`pose_gt.txt`, object rows with frame < 5). Upstream files untouched.
4. Second run: 5/5 frames, PASS in ~5 s. Repeated without volume (non-root user `mmt`, temp output dir): PASS,
   numbers vary slightly between runs (RANSAC).

All containers were run with `--cpus=3`.

## Result

```
[demo] using the first 5 frames (11 timestamps listed upstream)
Processing Frame: 1
the relative pose error of estimated camera pose, t: 5.3604% R: 0.0335deg/m
estimated and ground truth object speed: 55.6505km/h 53.0570km/h 2.5935km/h
the relative pose error of the object, t: 5.1530% R: 0.3671deg/m
the object speed error, s: 4.8882%
Processing Frame: 2
the relative pose error of estimated camera pose, t: 5.1755% R: 0.0433deg/m
estimated and ground truth object speed: 50.7022km/h 57.2710km/h 6.5688km/h
the object speed error, s: 11.4696%
Processing Frame: 3
the relative pose error of estimated camera pose, t: 4.5711% R: 0.0535deg/m
estimated and ground truth object speed: 53.8651km/h 52.8758km/h 0.9893km/h
the object speed error, s: 1.8710%
Processing Frame: 4
the relative pose error of estimated camera pose, t: 4.6820% R: 0.0689deg/m
estimated and ground truth object speed: 58.3260km/h 56.9260km/h 1.4000km/h
the object speed error, s: 2.4594%
median tracking time: 0.1741
mean tracking time: 0.1522
[demo] sequence /mmt/kitti_sample: exit code 0, frames processed 5/5, camera RPE lines 4, object speed lines 4
[demo] images written: 16 in /out
[demo] RESULT: PASS
```

The saved images (`Object_Speed_*.png`, `Sparse_Static_Features_and_Dense_Object_Points_*.png`,
`Camera_and_Object_Trajectories_*.png`, `traj.png`) show the tracked car with its estimated speed box (e.g. 58.32 km/h
on frame 4).

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/halajun__multimot_track.git
cd halajun__multimot_track
docker build -t osrr/halajun__multimot_track:demo .
docker run --rm --cpus=3 osrr/halajun__multimot_track:demo
# keep logs and images
mkdir -p out && docker run --rm --cpus=3 -u "$(id -u):$(id -g)" -v "$PWD/out:/out" -e MMT_OUT_DIR=/out \
    osrr/halajun__multimot_track:demo
# another prepared sequence (same layout as kitti_sample: times.txt, image/, depth/, flow/, semantic/,
# pose_gt.txt, object_pose.txt) and settings
docker run --rm --cpus=3 -v <data>:/data osrr/halajun__multimot_track:demo /mmt/docker/run_demo.sh /data /data/<settings>.yaml
```

On a host whose default Docker runtime is nvidia, add `-e NVIDIA_VISIBLE_DEVICES=void`; no GPU is used.

## Limitations / notes

- Only the 5 bundled frames could be run; the full KITTI tracking sequences with precomputed flow (PWC-Net) and
  instance masks used in the paper are not distributed with this repo, so the paper's per-sequence tables were not
  reproduced; the per-frame errors are of the expected kind and plausible (camera RPE ~5 %, object speed within
  1-7 km/h of ground truth).
- The sample is internally inconsistent (11 timestamps / object rows up to frame 11 vs 5 frames of data); the demo
  trims it to the 5 existing frames. On macOS the out-of-bounds write presumably went unnoticed.
- Results vary slightly from run to run (RANSAC, threads).
- The Pangolin map viewer is never started upstream (thread commented out); the OpenCV windows are replaced by PNG
  files through the `LD_PRELOAD` shim.
- `-march=native` was removed from all builds (upstream uses it); this does not change the algorithm.
- The author recommends the follow-up VDO-SLAM repository for current use.

**Result note (reviewer):** recorded as *partial*, not *success*: the pipeline runs and tracks the car correctly on the 5 bundled KITTI frames, but the full sequences with precomputed flow and instance masks used in the paper are not distributed, so none of the paper's per-sequence tables were reproduced.
