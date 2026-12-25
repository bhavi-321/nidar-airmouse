#!/usr/bin/env bash
# Installs the whole team environment. Safe to run again: finished steps are skipped.
#   ./install.sh              everything (asks for your password once, for the Ubuntu packages)
#   ./install.sh --no-apt     skip the Ubuntu packages (no password)
#   ./install.sh --ml         also PyTorch and YOLO (about 6 GB more)
#   JOBS=2 ./install.sh       use fewer processor cores, for laptops with 8 GB of memory
source "$(dirname "$0")/scripts/common.sh"; cd "$ROOT" || exit 1
set -eo pipefail
APT=1; ML=
for a in "$@"; do case "$a" in --no-apt) APT=;; --ml) ML=1;; *) sed -n 2,6p "$0"; exit 1;; esac; done
[ "$(id -u)" != 0 ] || die "don't use sudo: run ./install.sh as your normal user"
grep -q "VERSION_ID=\"$UBUNTU_VERSION\"" /etc/os-release || die "Ubuntu $UBUNTU_VERSION is needed"
case "$ROOT" in *[[:space:]]*) die "the path must not contain spaces: $ROOT";; esac
# Compilers need about 2 GB of memory each
MEM=$(awk '/MemTotal/ {print int($2 / 2000000)}' /proc/meminfo); CPU=$(nproc)
JOBS=${JOBS:-$(( MEM < CPU ? (MEM > 0 ? MEM : 1) : CPU ))}
need_space() { local free; free=$(df -BG --output=avail "$ROOT" | tail -1 | tr -dc 0-9); [ "$free" -ge "$1" ] || die "only $free GB free, $1 GB needed"; }
LOGS="$ROOT/logs"; mkdir -p "$LOGS" deps
run() { local log="$LOGS/install_$1.log"; shift; "$@" >"$log" 2>&1 || { tail -25 "$log"; die "failed. Full log: $log"; }; }

say "1/6 Ubuntu and ROS packages"
MISSING=$(apt_missing)
if [ -z "$MISSING" ]; then echo "all installed"
elif [ -z "$APT" ]; then echo "skipped (--no-apt). Missing:" $MISSING
else
    need_space 15
    if ! apt-cache policy ros-jazzy-desktop 2>/dev/null | grep -q packages.ros.org; then     # docs.ros.org/en/jazzy
        sudo apt-get update; sudo apt-get install -y curl software-properties-common; sudo add-apt-repository -y universe
        v=$(curl -s https://api.github.com/repos/ros-infrastructure/ros-apt-source/releases/latest | grep -F tag_name | cut -d'"' -f4)
        [ -n "$v" ] || die "cannot reach GitHub"
        curl -fL -o /tmp/ros2-apt-source.deb "https://github.com/ros-infrastructure/ros-apt-source/releases/download/$v/ros2-apt-source_$v.noble_all.deb"
        sudo apt-get install -y /tmp/ros2-apt-source.deb
    fi
    if ! apt-cache policy gz-harmonic 2>/dev/null | grep -q packages.osrfoundation.org; then  # gazebosim.org/docs/harmonic
        sudo apt-get install -y curl
        sudo curl -fsSL https://packages.osrfoundation.org/gazebo.gpg -o /usr/share/keyrings/pkgs-osrf-archive-keyring.gpg
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/pkgs-osrf-archive-keyring.gpg] https://packages.osrfoundation.org/gazebo/ubuntu-stable noble main" | sudo tee /etc/apt/sources.list.d/gazebo-stable.list >/dev/null
    fi
    sudo apt-get update
    # shellcheck disable=SC2086
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y $MISSING
fi
[ -f /opt/ros/jazzy/setup.bash ] || die "ROS 2 Jazzy is missing: run ./install.sh without --no-apt"

say "2/6 Python packages (.venv)"
[ -x .venv/bin/python ] || python3 -m venv --system-site-packages .venv
touch .venv/COLCON_IGNORE deps/COLCON_IGNORE
export PYTHONNOUSERSITE=1
run pip .venv/bin/pip install --disable-pip-version-check -r config/requirements.txt
if [ -n "$ML" ]; then
    need_space 12
    run ml .venv/bin/pip install --disable-pip-version-check -c config/requirements.txt torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cu126
    run ml2 .venv/bin/pip install --disable-pip-version-check --no-deps -r config/requirements-ml.txt
    run ml3 .venv/bin/pip install --disable-pip-version-check -c config/requirements.txt polars onnx onnxslim nvidia-ml-py
fi
echo "done"

say "3/6 PX4 $PX4_TAG (the longest step)"
need_space 6
if [ ! -d "$PX4_DIR/.git" ]; then
    rm -rf "$PX4_DIR.part"
    run px4_download git clone -q --depth 1 -b "$PX4_TAG" --recurse-submodules --shallow-submodules https://github.com/PX4/PX4-Autopilot.git "$PX4_DIR.part"
    mv "$PX4_DIR.part" "$PX4_DIR"
fi
[ "$(git -C "$PX4_DIR" rev-parse HEAD)" = "$PX4_COMMIT" ] || die "deps/PX4-Autopilot is not $PX4_TAG. Delete that folder and run ./install.sh again"
for p in patches/px4-*.patch; do
    git -C "$PX4_DIR" apply --reverse --check "$ROOT/$p" 2>/dev/null || git -C "$PX4_DIR" apply "$ROOT/$p"
done
run px4_build clean make -C "$PX4_DIR" j="$JOBS" px4_sitl
echo "built"

say "4/6 Micro XRCE-DDS Agent $AGENT_TAG"
if [ "$(cat "$AGENT_DIR/version" 2>/dev/null)" = "$AGENT_TAG $FASTDDS_TAG $FASTCDR_TAG" ]; then echo "already built"
else
    need_space 4
    rm -rf "$AGENT_SRC" "$AGENT_DIR"
    run agent_download git clone -q --depth 1 -b "$AGENT_TAG" https://github.com/eProsima/Micro-XRCE-DDS-Agent.git "$AGENT_SRC"
    [ "$(git -C "$AGENT_SRC" rev-parse HEAD)" = "$AGENT_COMMIT" ] || die "the agent's $AGENT_TAG has changed"
    sed -i "s|set(_fastdds_tag 3.x)|set(_fastdds_tag $FASTDDS_TAG)|; s|set(_fastcdr_tag 2.2.x)|set(_fastcdr_tag $FASTCDR_TAG)|" "$AGENT_SRC/CMakeLists.txt"
    grep -q "$FASTDDS_TAG" "$AGENT_SRC/CMakeLists.txt" && grep -q "$FASTCDR_TAG" "$AGENT_SRC/CMakeLists.txt" || die "could not pin Fast-DDS"
    run agent_configure clean cmake -S "$AGENT_SRC" -B "$AGENT_SRC/build" -DCMAKE_INSTALL_PREFIX="$AGENT_DIR" -DCMAKE_INSTALL_RPATH="$AGENT_DIR/lib"
    run agent_build clean make -C "$AGENT_SRC/build" -j"$JOBS"
    run agent_install clean make -C "$AGENT_SRC/build" install
    rm -rf "$AGENT_SRC"
    echo "$AGENT_TAG $FASTDDS_TAG $FASTCDR_TAG" >"$AGENT_DIR/version"
    echo "built"
fi

say "5/6 ROS 2 workspace"
git submodule update --init --depth 1 src/px4_msgs || git submodule update --init src/px4_msgs
JOBS="$JOBS" scripts/build.sh

say "6/6 Check"
scripts/check.sh
