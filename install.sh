#!/usr/bin/env bash
# Installs the whole team environment. Safe to run again: finished steps are skipped.
#   ./install.sh              everything (asks for your password once, for the Ubuntu packages)
#   ./install.sh --no-apt     skip the Ubuntu packages (no password)
#   ./install.sh --ml         also PyTorch and YOLO (about 6 GB more)
#   JOBS=2 ./install.sh       use fewer processor cores, if the memory is too small
source "$(dirname "$0")/scripts/common.sh"; cd "$ROOT" || exit 1
set -eo pipefail
APT=1; ML=
for a in "$@"; do case "$a" in --no-apt) APT=;; --ml) ML=1;; *) sed -n 2,6p "$0"; exit 1;; esac; done
[ "$(id -u)" != 0 ] || die "don't use sudo: run ./install.sh as your normal user"
[ "$(uname -s)" = Linux ] || die "this is not Linux. On a Mac, run it inside a virtual machine with Ubuntu: README, section 1"
grep -q "VERSION_ID=\"$UBUNTU_VERSION\"" /etc/os-release || die "Ubuntu $UBUNTU_VERSION is needed, this is $(. /etc/os-release; echo "$PRETTY_NAME")"
case "$ROOT" in *[[:space:]]*) die "the path must not contain spaces: $ROOT";; esac
# Compilers need about 2 GB of memory each
MEM=$(awk '/MemTotal/ {print int($2 / 2000000)}' /proc/meminfo); CPU=$(nproc)
JOBS=${JOBS:-$(( MEM < CPU ? (MEM > 0 ? MEM : 1) : CPU ))}
[ "$MEM" -ge 3 ] || echo "Only little memory. In a virtual machine: shut it down and give it 8 GB, better 10 GB"
trap 'die "stopped in line $LINENO. Run ./install.sh again: it goes on where it stopped. If it stops here again, send us these lines"' ERR
need_space() { local free; free=$(df -BG --output=avail "$ROOT" | tail -1 | tr -dc 0-9); [ "$free" -ge "$1" ] || die "only $free GB free, $1 GB needed"; }
LOGS="$ROOT/logs"; mkdir -p "$LOGS" deps
run() {
    local log="$LOGS/install_$1.log"; shift
    "$@" >"$log" 2>&1 && return
    tail -25 "$log"
    grep -qiE "do not match the hashes|incompleteread|connection (broken|reset|timed out)|failed to (establish|connect)|could not resolve|name resolution|early eof|rpc failed|tls connection" "$log" &&
        echo "This looks like the internet connection: it is bad, or was away. Nothing is wrong with your computer."
    die "this step failed. Run ./install.sh again: it goes on where it stopped. The whole log:   less $log"
}
apt_get() { sudo DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 -o Acquire::Retries=5 "$@"; }       # a new Ubuntu updates itself first: wait for it
fetch() { curl -fsSL --retry 5 --retry-all-errors --connect-timeout 20 "$@"; }

say "1/6 Ubuntu and ROS packages"
MISSING=$(apt_missing)
if [ -z "$MISSING" ]; then echo "all installed"
elif [ -z "$APT" ]; then echo "skipped (--no-apt). Missing:" $MISSING
else
    need_space 15
    if ! apt-cache policy ros-jazzy-desktop 2>/dev/null | grep -q packages.ros.org; then     # docs.ros.org/en/jazzy
        retry 3 apt_get update; retry 3 apt_get install -y curl software-properties-common; retry 3 sudo add-apt-repository -y universe
        v=$(fetch -I -o /dev/null -w '%{url_effective}' https://github.com/ros-infrastructure/ros-apt-source/releases/latest) || die "cannot reach GitHub"
        v=${v##*/}
        fetch -o "$LOGS/ros2-apt-source.deb" "https://github.com/ros-infrastructure/ros-apt-source/releases/download/$v/ros2-apt-source_$v.noble_all.deb"
        cp "$LOGS/ros2-apt-source.deb" /tmp/ && apt_get install -y /tmp/ros2-apt-source.deb        # apt can't read files in your home folder
    fi
    if ! apt-cache policy gz-harmonic 2>/dev/null | grep -q packages.osrfoundation.org; then  # gazebosim.org/docs/harmonic
        retry 3 apt_get install -y curl
        fetch https://packages.osrfoundation.org/gazebo.gpg | sudo tee /usr/share/keyrings/pkgs-osrf-archive-keyring.gpg >/dev/null
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/pkgs-osrf-archive-keyring.gpg] https://packages.osrfoundation.org/gazebo/ubuntu-stable noble main" | sudo tee /etc/apt/sources.list.d/gazebo-stable.list >/dev/null
    fi
    retry 3 apt_get update
    # shellcheck disable=SC2086
    retry 5 apt_get install -y $MISSING
fi
[ -f /opt/ros/jazzy/setup.bash ] || die "ROS 2 Jazzy is missing: run ./install.sh without --no-apt"

say "2/6 Python packages (.venv)"
.venv/bin/python -m pip --version >/dev/null 2>&1 || python3 -m venv --clear --system-site-packages .venv
touch .venv/COLCON_IGNORE deps/COLCON_IGNORE
export PYTHONNOUSERSITE=1
PIP=(retry 5 .venv/bin/python -m pip install --disable-pip-version-check --timeout 60)
run pip_update "${PIP[@]}" "pip==$PIP_VERSION"
PIP+=(--resume-retries 20)
run pip "${PIP[@]}" -r config/requirements.txt
if [ -n "$ML" ]; then
    need_space 12
    [ "$(uname -m)" = x86_64 ] || die "--ml needs an NVIDIA card. Run ./install.sh without it"
    run ml "${PIP[@]}" -c config/requirements.txt torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cu126
    run ml2 "${PIP[@]}" --no-deps -r config/requirements-ml.txt
    run ml3 "${PIP[@]}" -c config/requirements.txt polars onnx onnxslim nvidia-ml-py
fi
echo "done"

say "3/6 PX4 $PX4_TAG (the longest step)"
need_space 6
px4_download() {        # in about 40 parts. After a broken connection it goes on with the missing ones
    if [ "$(git -C "$PX4_DIR.part" rev-parse HEAD 2>/dev/null)" != "$PX4_COMMIT" ]; then
        rm -rf "$PX4_DIR.part"
        git clone --depth 1 -b "$PX4_TAG" https://github.com/PX4/PX4-Autopilot.git "$PX4_DIR.part" || return
    fi
    git -C "$PX4_DIR.part" submodule update --init --recursive --depth 1 --jobs 4
}
if [ ! -d "$PX4_DIR/.git" ]; then
    run px4_download retry 5 px4_download
    mv "$PX4_DIR.part" "$PX4_DIR"
fi
[ "$(git -C "$PX4_DIR" rev-parse HEAD)" = "$PX4_COMMIT" ] || die "deps/PX4-Autopilot is not $PX4_TAG. Delete that folder and run ./install.sh again"
for p in patches/px4-*.patch; do
    git -C "$PX4_DIR" apply --reverse --check "$ROOT/$p" 2>/dev/null || git -C "$PX4_DIR" apply "$ROOT/$p"
done
run px4_build retry 3 clean make -C "$PX4_DIR" j="$JOBS" px4_sitl         # downloads something, too
echo "built"

say "4/6 Micro XRCE-DDS Agent $AGENT_TAG"
if [ "$(cat "$AGENT_DIR/version" 2>/dev/null)" = "$AGENT_TAG $FASTDDS_TAG $FASTCDR_TAG" ]; then echo "already built"
else
    need_space 4
    rm -rf "$AGENT_SRC" "$AGENT_DIR"
    run agent_download retry 5 git clone --depth 1 -b "$AGENT_TAG" https://github.com/eProsima/Micro-XRCE-DDS-Agent.git "$AGENT_SRC"
    [ "$(git -C "$AGENT_SRC" rev-parse HEAD)" = "$AGENT_COMMIT" ] || die "the agent's $AGENT_TAG has changed"
    sed -i "s|set(_fastdds_tag 3.x)|set(_fastdds_tag $FASTDDS_TAG)|; s|set(_fastcdr_tag 2.2.x)|set(_fastcdr_tag $FASTCDR_TAG)|" "$AGENT_SRC/CMakeLists.txt"
    grep -q "$FASTDDS_TAG" "$AGENT_SRC/CMakeLists.txt" && grep -q "$FASTCDR_TAG" "$AGENT_SRC/CMakeLists.txt" || die "could not pin Fast-DDS"
    run agent_configure clean cmake -S "$AGENT_SRC" -B "$AGENT_SRC/build" -DCMAKE_INSTALL_PREFIX="$AGENT_DIR" -DCMAKE_INSTALL_RPATH="$AGENT_DIR/lib"
    run agent_build retry 5 clean make -C "$AGENT_SRC/build" -j"$JOBS"
    run agent_install clean make -C "$AGENT_SRC/build" install
    rm -rf "$AGENT_SRC"
    echo "$AGENT_TAG $FASTDDS_TAG $FASTCDR_TAG" >"$AGENT_DIR/version"
    echo "built"
fi

say "5/6 ROS 2 workspace"
run px4_msgs retry 5 git submodule update --init --depth 1 src/px4_msgs
JOBS="$JOBS" scripts/build.sh

say "6/6 Check"
scripts/check.sh || exit 1
