# NIDAR AirMouse: team setup

One setup for everybody: the same versions, the same simulated drone, the same commands.

**PX4 1.17.0, ROS 2 Jazzy, Gazebo Harmonic, Micro XRCE-DDS Agent 3.0.1, Ubuntu 24.04**

- [1. Install](#1-install)
- [2. First flight](#2-first-flight)
- [3. Every day](#3-every-day)
- [4. What you can use in your code](#4-what-you-can-use-in-your-code)
- [5. Add your own package](#5-add-your-own-package)
- [6. Working together with Git](#6-working-together-with-git)
- [7. When something goes wrong](#7-when-something-goes-wrong)
- [8. How it is built](#8-how-it-is-built)
- [9. The real drone](#9-the-real-drone)

## 1. Install

**You need:** a computer with Ubuntu 24.04 (not a virtual machine: Gazebo needs the graphics card), 8 GB of memory
(16 GB is better), 15 GB of free disk space, and access to this repository.

**Step 1. Get access to GitHub on your computer** (once per computer):

```bash
sudo apt install -y git gh
gh auth login          # GitHub.com > HTTPS > Yes > Login with a web browser
```

**Step 2. Download and install:**

```bash
gh repo clone bhavi-321/nidar-airmouse ~/nidar-airmouse
cd ~/nidar-airmouse
./install.sh
```

It asks for your password once, for the Ubuntu packages. Everything else goes into this folder. If it stops with an error, fix the
cause and run it again: finished steps are skipped.

| Step | What it does | Where |
|---|---|---|
| 1 | ROS 2 Jazzy, Gazebo Harmonic, compilers ([config/apt.txt](config/apt.txt)) | Ubuntu |
| 2 | Python packages, exact versions ([config/requirements.txt](config/requirements.txt)) | `.venv/` |
| 3 | Downloads and builds PX4 | `deps/PX4-Autopilot/` |
| 4 | Downloads and builds the agent, the link between PX4 and ROS 2 | `deps/agent/` |
| 5 | Builds the ROS 2 packages in `src/` | `build/`, `install/` |
| 6 | Checks everything | |

The folder takes about 3 GB when finished, and ROS and Gazebo several GB more. The first installation took 51 minutes on a
12-core laptop with ROS and Gazebo already installed. Most of it depends on your internet connection.

Options: `--no-apt` skips step 1. `--ml` adds PyTorch and YOLO for NVIDIA cards (about 6 GB more). `JOBS=2 ./install.sh` uses less
memory while building.

**Already have PX4 or another ROS workspace?** Leave it as it is. This setup doesn't touch or use it.

**Step 3. Check,** any time you are unsure whether your computer is like everybody else's:

```bash
scripts/check.sh
```

## 2. First flight

Maximize your terminal window, then start the simulator:

```bash
cd ~/nidar-airmouse
scripts/start.sh
```

Gazebo opens with the drone, and the terminal splits into panes. Wait for the green `READY` in the top left pane. Then click the pane
below it, "your commands", and type:

```bash
python scripts/test_sim.py       # does every sensor arrive in ROS 2?
python examples/hover.py         # take off to 1.5 m, hover for 10 s, land
```

You are set up. To stop everything, click the bottom left pane and type `tmux kill-server`, then press Enter.

## 3. Every day

| | |
|---|---|
| `source env.sh` | **first, in every new terminal** (not needed for the `scripts/*.sh` commands and in the "your commands" pane) |
| `scripts/start.sh` | simulator on the airfield |
| `scripts/start.sh nidar_sensor_lab --rviz` | a room with walls, and all sensors shown in RViz |
| `scripts/start.sh nidar_practice --rviz` | a small maze, 5 x 5 m, with one person |
| `scripts/start.sh nidar_maze --rviz` | the maze, 15 x 15 m, with six people |
| `scripts/start.sh --light` | smaller, slower camera pictures, for computers without an NVIDIA card |
| `scripts/start.sh --qgc` | when you use QGroundControl: start this first, then open QGroundControl |
| `scripts/build.sh` | build after changing or adding a package. Then `source env.sh` again |
| `scripts/px4.sh param show EKF2_OF_CTRL` | read a PX4 parameter. Any other PX4 command works the same way |
| `scripts/check.sh` | is my computer set up correctly? |

`--rviz`, `--light` and `--qgc` work with every world and can be combined. Stop the simulator before you start another world.

**The panes.** `start.sh` uses tmux to show the logs live while the simulator runs:

```
window "sim"                                window "more"
┌ simulator ──────┬ PX4 ────────────┐       ┌ agent ────────────────────────────┐
├ your commands ──┼ sensors ────────┤       ├ Gazebo ───────────────────────────┤
└─────────────────┴─────────────────┘       └───────────────────────────────────┘
```

| Do this | To |
|---|---|
| Click a pane, turn the mouse wheel | select it, scroll back |
| Ctrl+B, then `n` | go to the other window |
| Ctrl+B, then `z` | make one pane full size, and back |
| Ctrl+C in the "simulator" pane, then Enter | **stop everything** |
| Ctrl+B, then `d` | leave the panes, the simulator keeps running. `scripts/start.sh` brings them back |

**Closing the terminal window doesn't stop the simulator.** Run `scripts/start.sh` to get the panes back, then stop it there.

The real work is in `scripts/start_config.sh`, which `start.sh` runs in the "simulator" pane. It takes the same options and also works
on its own, without panes.

Python files you only edit don't need a new build.

QGroundControl is optional:
[download](https://docs.qgroundcontrol.com/master/en/qgc-user-guide/getting_started/download_and_install.html). Without `--qgc`, a
small stand-in ground station runs, because PX4 doesn't arm without one.

## 4. What you can use in your code

The simulated drone `nidar_x500` has the sensors and the size of our real one (565 mm from guard to guard, 365 mm from motor to motor) and no GPS.
Its weight and motors are still those of PX4's x500.

| Topic | Type | Rate | |
|---|---|---|---|
| `/scan` | `sensor_msgs/LaserScan` | 10 | RPLIDAR C1, 360° |
| `/oakd/rgb/image_raw`, `camera_info` | `sensor_msgs/Image`, `CameraInfo` | 30 | OAK-D Lite, 1280 × 720 |
| `/oakd/depth/image_raw`, `camera_info` | same | 15 | depth in metres, 640 × 480 |
| `/oakd/depth/points` | `sensor_msgs/PointCloud2` | 15 | |
| `/mtf01/range` | `sensor_msgs/Range` | 50 | distance to the floor |
| `/nidar/odom` and TF | `nav_msgs/Odometry` | 100 | where PX4 thinks the drone is |
| `/fmu/out/vehicle_optical_flow`, `distance_sensor` | `px4_msgs` | 50 | raw MTF-01 data |
| `/fmu/out/...` | `px4_msgs` | | everything else PX4 sends |
| `/fmu/in/...` | `px4_msgs` | | commands to PX4, see [examples/hover.py](examples/hover.py) |

Five things that cost everybody an afternoon once:

- **Topic names have versions.** It is `/fmu/out/vehicle_status_v1`, not `/fmu/out/vehicle_status`. `hover.py` has a small function
  for it.
- **PX4 topics need "best effort".** Use `qos_profile_sensor_data` when you subscribe, otherwise nothing arrives.
- **PX4 uses other axes than ROS.** PX4: x north, y east, **z down**. ROS: x east, y north, z up. `nidar_sim.frames` converts.
- **Use simulated time** in nodes that use sensor data: `--ros-args -p use_sim_time:=true`.
- **Don't trust PX4's height above rubble.** At its edge PX4 believes wrong distances to the floor and keeps the error: in our flights up to
  73 cm, once into the roof net of the maze. Compare it with the raw distance in `/fmu/out/distance_sensor`.

Frames: `odom` → `base_link` (x forward, y left, z up) → `rplidar_link`, `oakd_link` → `oakd_rgb_optical_frame`, `flow_link`,
`lidar_sensor_link`. Positions are in [src/nidar_sim/config/sensors.yaml](src/nidar_sim/config/sensors.yaml).

## 5. Add your own package

```bash
source env.sh
cd src && ros2 pkg create my_package --build-type ament_python --dependencies rclpy && cd ..
scripts/build.sh && source env.sh
```

Always build with `scripts/build.sh`, not with plain `colcon build`: your programs then run with the team's Python packages.

A new Python package goes into `config/requirements.txt` with its exact version, a new Ubuntu package into `config/apt.txt`. Never
`pip install` numpy or opencv-python: they break ROS's camera code.

## 6. Working together with Git

Once:

```bash
git config --global user.name "Your Name"
git config --global user.email "the email of your GitHub account"
```

For every piece of work:

```bash
git switch main && git pull                       # start from the newest version
git submodule update --init
git switch -c lidar-filter                        # a branch named after the work
#   ... edit, test in the simulator ...
git status                                        # look at what you changed
git add src/my_package                            # add only what belongs to it
git commit -m "Filter LiDAR points on the drone's own frame"
git push -u origin lidar-filter
gh pr create                                      # ask for it to be merged
```

- `main` must always work. Nobody pushes to it directly, and one other person looks at every pull request.
- If `git pull` changed `versions.env`, `config/`, `patches/` or `install.sh`, run `./install.sh` again.
- Never commit passwords, recordings, or files above 10 MB.
- **Don't update PX4, `px4_msgs` or the agent on your own.** PX4 and `px4_msgs` must have the same version, or messages get lost.
  To change a version, edit [versions.env](versions.env) in a pull request. Then everybody changes together.

## 7. When something goes wrong

Run `scripts/check.sh` first. Then:

| You see | Do this |
|---|---|
| `PX4 gives no position: starting it again` | Nothing. PX4 1.17 sometimes gets stuck while starting, and the script repeats it |
| `/fmu/out/battery_status` stops, PX4 says `Battery unhealthy` | Restart the simulator. A timer inside PX4's simulator sometimes hangs |
| `test_sim.py`: `WRONG /oakd/rgb/image_raw`, about half the pictures | Start without `--rviz` for this test: both together are a lot of data |
| `already running` | The simulator still runs, maybe without a window. `scripts/start.sh` without options shows it |
| `port 8888 is in use` | An agent from another project is running. Close it |
| `another PX4 simulator is running` | Close it. If no window is left: `pkill -x px4` |
| `ros2 topic list` shows no `/fmu` topics | `source env.sh` in that terminal. Is the simulator still running? |
| Topics are listed, but no data arrives | "best effort" is missing, see [4](#4-what-you-can-use-in-your-code) |
| `PX4 is not ready to arm` | The message lists PX4's reasons. Restart the simulator if the drone lies on its side |
| `package 'my_package' not found` | `scripts/build.sh`, then `source env.sh` |
| `_ARRAY_API not found`, `numpy` errors | You are not in the environment: `source env.sh` |
| The computer freezes or `Killed` during the installation | Too little memory: `JOBS=2 ./install.sh` |
| `TOO SLOW`, the simulator crawls | `scripts/start.sh --light`, without `--rviz`, and close other programs |
| `its driver doesn't work` (NVIDIA) | Often after an Ubuntu update. `sudo apt update && sudo apt full-upgrade`, then restart. Still broken: `sudo ubuntu-drivers install`, then restart |
| Teammates can't see my topics | Intended: every simulation stays on its own computer, so nobody flies somebody else's drone |

Logs are in `logs/`: `install_*.log`, `px4.log`, `gazebo.log`, `agent.log`, `sensors.log`. **The next start overwrites them.**
When you ask for help, send the output of `scripts/check.sh` and the last lines of the right log.

**Start over:** delete `deps`, `.venv`, `build` and `install`, then run `./install.sh`. **Remove everything:** delete the folder.

## 8. How it is built

```
versions.env            the team's versions, in one place
install.sh              installs everything
env.sh                  the environment for a terminal
config/                 package lists
patches/                our one change to PX4: it also sends the MTF-01's raw data
scripts/                start (start.sh runs start_config.sh), build, check, test
examples/hover.py       a complete small flight
sim/                    the drone, its PX4 settings (airframes) and the worlds
src/px4_msgs/           PX4's message definitions (Git submodule)
src/nidar_sim/          brings the simulated sensors into ROS 2
src/                    your packages go here
deps/ .venv/ logs/      created on your computer, not in Git
```

```
Gazebo ── sensors ──────────────► ros_gz_bridge ──► /scan, /oakd/...
   │                                                                      your code
   └── IMU, flow, range ──► PX4 ◄── XRCE-DDS agent ──► /fmu/out/..., /fmu/in/...
```

Why some things are the way they are:

- **PX4 and the agent are inside this folder,** so other projects on your computer can't change them.
- **`env.sh` removes other ROS workspaces** that `~/.bashrc` may load. A second `px4_msgs` causes errors that are hard to find.
- **The agent's libraries are pinned.** On its own, version 3.0.1 downloads the newest Fast-DDS of the day, which failed to build on
  17 December 2026.
- **PX4 and Gazebo start without the ROS environment,** because ROS brings its own copy of Gazebo's libraries.
- **apt packages can't be pinned.** ROS and Gazebo packages are the newest Jazzy and Harmonic builds.

**GitHub > Actions > fresh install** runs `install.sh` on an empty Ubuntu computer. Run it after changing a version.

## 9. The real drone

**This repository is for the simulator.** Nothing in it has been tested on a real drone.

- `examples/hover.py` has no safety checks. Don't fly a real drone with it.
- Don't copy the parameters from `sim/airframes/` to the Pixhawk. Some, like the hover thrust, are only right in the simulator.
- The Pixhawk must run the same PX4 version (1.17.0) as `px4_msgs` here.

## Credits

Based on the first team setup by snehashendre. Uses [PX4](https://px4.io), [ROS 2](https://docs.ros.org/en/jazzy/),
[Gazebo](https://gazebosim.org), [Micro XRCE-DDS](https://micro-xrce-dds.docs.eprosima.com) and
[px4_msgs](https://github.com/PX4/px4_msgs).
