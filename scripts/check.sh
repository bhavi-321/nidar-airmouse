#!/usr/bin/env bash
# Is this computer set up like everybody else's? Changes nothing.
source "$(dirname "$0")/common.sh"; cd "$ROOT" || exit 1
BAD=0
ok() { printf '  \033[32mok\033[0m    %s\n' "$*"; }
bad() { printf '  \033[31mWRONG\033[0m %s\n' "$*"; BAD=$((BAD + 1)); }
note() { printf '  \033[33mnote\033[0m  %s\n' "$*"; }
same() { if [ "$2" = "$3" ]; then ok "$1 $2"; else bad "$1: ${2:-missing}, expected $3"; fi; }
IN_TERMINAL=$AMENT_PREFIX_PATH
MEM=$(awk '/MemTotal/ {print int($2 / 1000000 + 0.5)}' /proc/meminfo)
note "this computer: $(uname -m), $(nproc) processor cores, $MEM GB of memory$(is_vm && echo ", virtual machine ($(systemd-detect-virt --vm))")"
[ "$MEM" -ge 7 ] || note "less than 8 GB of memory: the simulator may be slow or stop. Give a virtual machine 8 GB, better 10 GB"
source env.sh >/dev/null 2>&1
same "Ubuntu" "$(. /etc/os-release; echo "$VERSION_ID")" "$UBUNTU_VERSION"
M=$(apt_missing | paste -sd' '); if [ -z "$M" ]; then ok "Ubuntu and ROS packages"; else bad "packages missing: $M"; fi
same "ROS 2" "$ROS_DISTRO" "$ROS_DISTRO_WANTED"
case "$(clean gz sim --versions 2>/dev/null | head -1)" in 8.*) ok "Gazebo Harmonic";; *) bad "Gazebo Harmonic (gz sim 8) is missing";; esac
same "PX4" "$(git -C deps/PX4-Autopilot rev-parse HEAD 2>/dev/null | cut -c1-10)" "$(echo "$PX4_COMMIT" | cut -c1-10)"
if [ -x "$PX4_BUILD/bin/px4" ]; then ok "PX4 simulator built"; else bad "PX4 simulator is not built"; fi
if grep -q vehicle_optical_flow "$PX4_BUILD/src/modules/uxrce_dds_client/dds_topics.h" 2>/dev/null; then ok "PX4 sends the MTF-01 topics"; else bad "PX4 was built without the MTF-01 topics"; fi
same "agent" "$(cat deps/agent/version 2>/dev/null)" "$AGENT_TAG $FASTDDS_TAG $FASTCDR_TAG"
same "agent in PATH" "$(command -v MicroXRCEAgent)" "$ROOT/deps/agent/bin/MicroXRCEAgent"
same "px4_msgs" "$(git -C src/px4_msgs rev-parse HEAD 2>/dev/null | cut -c1-10)" "$(echo "$PX4_MSGS_COMMIT" | cut -c1-10)"
same "px4_msgs in use" "$(ros2 pkg prefix px4_msgs 2>/dev/null)" "$ROOT/install/px4_msgs"
if ros2 pkg prefix nidar_sim >/dev/null 2>&1; then ok "nidar_sim built"; else bad "nidar_sim is not built: scripts/build.sh"; fi
W=$(python - <<'P' 2>&1
import importlib.metadata as m, re
wrong = []
for line in open('config/requirements.txt'):
    if '==' in line:
        n, v = line.strip().split('==')
        try: have = m.version(n)
        except m.PackageNotFoundError: have = 'missing'
        if have != v: wrong.append(f'{n} {have} (expected {v})')
print(', '.join(wrong))
P
); if [ -z "$W" ]; then ok "Python packages"; else bad "Python packages: $W"; fi
W=$(python -c 'import numpy, cv2, cv_bridge, rclpy, px4_msgs.msg, pymavlink' 2>&1 | tail -1); if [ -z "$W" ]; then ok "Python imports (numpy, OpenCV, cv_bridge, rclpy, px4_msgs)"; else bad "Python imports: $W"; fi
same "ROS 2 network" "$ROS_AUTOMATIC_DISCOVERY_RANGE" LOCALHOST
F=$(df -BG --output=avail . | tail -1 | tr -dc 0-9); if [ "$F" -ge 5 ]; then ok "$F GB of disk free"; else bad "only $F GB of disk free"; fi
L=$(du -sm "$PX4_BUILD/rootfs/log" 2>/dev/null | cut -f1); [ "${L:-0}" -lt 2000 ] || note "PX4's flight logs take $((L / 1000)) GB. Delete the ones you don't need: $PX4_BUILD/rootfs/log"
if nvidia-smi -L >/dev/null 2>&1; then ok "NVIDIA GPU usable"
elif is_vm; then note "virtual machine: scripts/start.sh draws without a graphics card, and uses small camera pictures"
elif lspci 2>/dev/null | grep -qi nvidia; then bad "this computer has an NVIDIA card, but its driver doesn't work (README, section 7)"
else note "no NVIDIA card: use scripts/start.sh --light if the simulator is slow"; fi
case "$IN_TERMINAL" in *px4_msgs*) case "$IN_TERMINAL" in *"$ROOT/install"*) ;; *) note "your ~/.bashrc loads another px4_msgs. env.sh removes it, but source env.sh in EVERY terminal";; esac;; esac
echo
if [ $BAD = 0 ]; then echo "Everything is right. Next: scripts/start.sh"; else echo "$BAD problem(s). Run ./install.sh, or see README section 7"; exit 1; fi
