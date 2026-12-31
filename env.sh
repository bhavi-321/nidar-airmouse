# The team environment. In every new terminal:   source ~/nidar-airmouse/env.sh
NIDAR_WS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; export NIDAR_WS
source "$NIDAR_WS/versions.env"
export PX4_DIR="$NIDAR_WS/deps/PX4-Autopilot"

# Forget other ROS workspaces, e.g. from ~/.bashrc: a second px4_msgs or agent causes errors that are hard to find.
PATH="$(printf %s "$PATH" | tr ':' '\n' | grep -vE '^/opt/ros/|/install/[^/]*/?bin$|/install/[^/]+/bin$|/\.venv/bin$|/px4_env/bin$' | paste -sd:)"
unset AMENT_PREFIX_PATH AMENT_CURRENT_PREFIX CMAKE_PREFIX_PATH COLCON_PREFIX_PATH LD_LIBRARY_PATH PYTHONPATH
unset ROS_DISTRO ROS_VERSION ROS_PYTHON_VERSION ROS_LOCALHOST_ONLY ROS_DOMAIN_ID

export PYTHONNOUSERSITE=1                           # ignore ~/.local: everybody gets the same Python packages
source /opt/ros/jazzy/setup.bash
if [ -f "$NIDAR_WS/.venv/bin/activate" ]; then source "$NIDAR_WS/.venv/bin/activate"; else echo "run ./install.sh first"; fi
if [ -f "$NIDAR_WS/install/setup.bash" ]; then source "$NIDAR_WS/install/setup.bash"; fi
export PATH="$NIDAR_WS/deps/agent/bin:$PATH"

export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST      # this computer only, not everybody on the Wi-Fi
export GZ_IP=127.0.0.1 GZ_PARTITION=nidar           # the same for Gazebo
export FASTRTPS_DEFAULT_PROFILES_FILE="$NIDAR_WS/config/fastdds.xml"        # otherwise many camera pictures get lost
