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

**You need:** a computer with Ubuntu 24.04, 8 GB of memory (16 GB is better) and 15 GB of free disk space. An NVIDIA card makes
the simulator faster, but it works without one. **On a Mac,** first do [Mac: Ubuntu in a virtual machine](#mac-ubuntu-in-a-virtual-machine).

**Step 1. Download and install.** Type this in a terminal in Ubuntu:

```bash
sudo apt update && sudo apt install -y git
git clone https://github.com/bhavi-321/nidar-airmouse.git ~/nidar-airmouse
cd ~/nidar-airmouse
./install.sh
```

If `git clone` asks for a user name, the repository is private: do "Once" in [section 6](#6-working-together-with-git) first.

The installer asks for your password at the start, for the Ubuntu packages. Everything else goes into this folder.

**If it stops, run `./install.sh` again.** It goes on where it stopped. Downloads that break off are repeated by themselves, several times.
Only if it stops at the same place twice, look into [section 7](#7-when-something-goes-wrong).

| Step | What it does | Where |
|---|---|---|
| 1 | ROS 2 Jazzy, Gazebo Harmonic, compilers ([config/apt.txt](config/apt.txt)) | Ubuntu |
| 2 | Python packages, exact versions ([config/requirements.txt](config/requirements.txt)) | `.venv/` |
| 3 | Downloads and builds PX4 | `deps/PX4-Autopilot/` |
| 4 | Downloads and builds the agent, the link between PX4 and ROS 2 | `deps/agent/` |
| 5 | Builds the ROS 2 packages in `src/` | `build/`, `install/` |
| 6 | Checks everything | |

The folder takes about 3 GB when finished, and ROS and Gazebo several GB more. The first installation took 51 minutes on a
12-core laptop with ROS and Gazebo already installed, and about 20 minutes on GitHub's test computers with 4 cores and a very fast line.
Most of it depends on your internet connection.

Options: `--no-apt` skips step 1. `--ml` adds PyTorch and YOLO for NVIDIA cards (about 6 GB more). `JOBS=2 ./install.sh` uses less
memory while building.

**Already have PX4 or another ROS workspace?** Leave it as it is. This setup doesn't touch or use it.

**Step 2. Check,** any time you are unsure whether your computer is like everybody else's:

```bash
scripts/check.sh
```

### Mac: Ubuntu in a virtual machine

This also works for a virtual machine on Windows. There, start with point 3 and take the normal Ubuntu 24.04 desktop image.

1. Install a program for virtual machines, for example [UTM](https://getutm.app) (free).
2. Download **Ubuntu 24.04 desktop** as an `.iso` file, not Ubuntu Server and not a newer Ubuntu. Which one? Look at Apple menu > About This Mac:
   - Chip **Apple** M1 or newer: `ubuntu-24.04.x-desktop-arm64.iso` from
     [cdimage.ubuntu.com](https://cdimage.ubuntu.com/releases/noble/release/)
   - Processor **Intel**: the normal image from [releases.ubuntu.com](https://releases.ubuntu.com/noble/)
3. Make a new virtual machine with this file. In UTM: *Virtualize* (not *Emulate*, that is many times slower) > *Linux*. Give it:

   | | At least | Better |
   |---|---|---|
   | Memory | 8 GB | 10 GB or more, but leave 6 GB for the Mac |
   | Processor cores | 4 | 6 |
   | Disk | 50 GB | 64 GB |

4. Install Ubuntu in it, restart, open a terminal **in Ubuntu**, and go on with step 1 above. Not in the Mac's own terminal.

In a virtual machine `scripts/start.sh` lets the processor draw all pictures, so that Gazebo doesn't depend on the graphics of the
virtual machine. That is slower: with 4 cores of a laptop the simulator ran at about half of real time, and faster with `--no-window`.
The drone flies the same, it only takes longer. If your virtual machine has good 3D graphics, you can try `scripts/start.sh --gpu`.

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
| `scripts/start.sh --light` | smaller, slower camera pictures and no shadows, for computers without an NVIDIA card. A virtual machine does this by itself |
| `scripts/start.sh --no-window` | without Gazebo's window: faster. Good together with `--rviz` |
| `scripts/start.sh --software` | the processor draws everything. For computers whose graphics card makes problems. Best with `--light` |
| `scripts/start.sh --qgc` | when you use QGroundControl: start this first, then open QGroundControl |
| `scripts/build.sh` | build after changing or adding a package. Then `source env.sh` again |
| `scripts/px4.sh param show EKF2_OF_CTRL` | read a PX4 parameter. Any other PX4 command works the same way |
| `scripts/check.sh` | is my computer set up correctly? |

These options work with every world and can be combined. Stop the simulator before you start another world.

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
- **Use simulated time** in all your nodes: `--ros-args -p use_sim_time:=true`, or like `hover.py`. On a slow computer one simulated second
  takes longer than a real one. With `time.time()` or `time.sleep()` your drone then flies differently on every computer.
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
sudo apt install -y gh
gh auth login          # GitHub.com > HTTPS > Yes > Login with a web browser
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
| `THESE PACKAGES DO NOT MATCH THE HASHES` during the installation | A download broke off. Nobody changed the packages, and your computer is fine. Get the newest version with `git pull`, then `./install.sh` again |
| `RPC failed`, `early EOF`, `Connection reset`, `Could not resolve host`, `No matching distribution found` | The internet connection. `./install.sh` again, it keeps what it has. If it happens again and again, try another network, for example your phone's |
| `Permission denied` after typing the name of a `.log` file | A log is a text to read, not a program: `less logs/install_pip.log`. Leave with `q` |
| `Release file ... is not valid yet`, or `certificate` errors | The clock is wrong, often after a virtual machine slept: `sudo systemctl restart systemd-timesyncd`, wait a moment, look at `date` |
| `Could not get lock /var/lib/dpkg/lock` | Ubuntu is updating itself. The installer waits up to 10 minutes. Then run it again |
| `no space left`, `only ... GB free` | Make the disk of the virtual machine bigger, or delete PX4's flight logs: `rm -r deps/PX4-Autopilot/build/px4_sitl_default/rootfs/log` |
| `PX4 gives no position: starting it again` | Nothing. PX4 1.17 sometimes gets stuck while starting, and the script repeats it |
| `/fmu/out/battery_status` stops, PX4 says `Battery unhealthy` | Restart the simulator. A timer inside PX4's simulator sometimes hangs |
| `test_sim.py`: `WRONG /oakd/rgb/image_raw`, only some of the pictures | `source env.sh` in **both** terminals: it gives ROS 2 enough memory for pictures ([config/fastdds.xml](config/fastdds.xml)). Then close other programs |
| `already running` | The simulator still runs, maybe without a window. `scripts/start.sh` without options shows it |
| `port 8888 is in use` | An agent from another project is running. Close it |
| `another PX4 simulator is running` | Close it. If no window is left: `pkill -x px4` |
| `ros2 topic list` shows no `/fmu` topics | `source env.sh` in that terminal. Is the simulator still running? |
| Topics are listed, but no data arrives | "best effort" is missing, see [4](#4-what-you-can-use-in-your-code) |
| `PX4 is not ready to arm` | The message lists PX4's reasons. Restart the simulator if the drone lies on its side |
| `package 'my_package' not found` | `scripts/build.sh`, then `source env.sh` |
| `_ARRAY_API not found`, `numpy` errors | You are not in the environment: `source env.sh` |
| The computer freezes or `Killed` during the installation | Too little memory: `JOBS=2 ./install.sh`. In a virtual machine: shut it down and give it more |
| `SLOW`, the simulator crawls | `scripts/start.sh --light`, without `--rviz`, or with `--no-window`, and close other programs |
| Gazebo's window stays black or closes, `Segmentation fault` in `logs/gazebo.log` | `scripts/start.sh --software --light` |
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
config/                 package lists, and ROS 2's settings for big messages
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
- **ROS 2 gets more shared memory** ([config/fastdds.xml](config/fastdds.xml)). Without it, one to two thirds of the camera pictures got lost.
- **PX4 and Gazebo start without the ROS environment,** because ROS brings its own copy of Gazebo's libraries.
- **apt packages can't be pinned.** ROS and Gazebo packages are the newest Jazzy and Harmonic builds.

**GitHub > Actions > fresh install** runs `install.sh` on two empty Ubuntu computers, one with an Intel or AMD processor and one with ARM,
like a virtual machine on a new Mac. Then it starts the simulator, tests the sensors and flies `hover.py`. It runs by itself for every
pull request that changes the setup. Merge only when both are green.

## 9. The real drone

**This repository is for the simulator.** Nothing in it has been tested on a real drone.

- `examples/hover.py` has no safety checks. Don't fly a real drone with it.
- Don't copy the parameters from `sim/airframes/` to the Pixhawk. Some, like the hover thrust, are only right in the simulator.
- The Pixhawk must run the same PX4 version (1.17.0) as `px4_msgs` here.

## Credits

Based on the first team setup by snehashendre. Uses [PX4](https://px4.io), [ROS 2](https://docs.ros.org/en/jazzy/),
[Gazebo](https://gazebosim.org), [Micro XRCE-DDS](https://micro-xrce-dds.docs.eprosima.com) and
[px4_msgs](https://github.com/PX4/px4_msgs).
