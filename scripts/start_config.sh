#!/usr/bin/env bash
# Used by start.sh: starts Gazebo, PX4, the agent and the sensors in ROS 2. Also works alone, without panes. Ctrl+C stops everything.
#   scripts/start.sh [WORLD] [--rviz] [--light] [--qgc] [--no-window] [--software | --gpu]
#     WORLD    nidar_airfield (default), nidar_sensor_lab, nidar_practice or nidar_maze
#     --rviz   also show the sensors in RViz
#     --light  smaller camera pictures, 5 per second: for computers without a working NVIDIA card
#     --qgc    you open QGroundControl yourself, so don't start the stand-in ground station
#     --no-window   don't open Gazebo's window. The simulator runs faster
#     --software  the processor draws all pictures. Slow, but works everywhere. A virtual machine does this by itself, with --light
#     --gpu       in a virtual machine: use its own graphics after all, and the full pictures
source "$(dirname "$0")/common.sh"; cd "$ROOT" || exit 1
WAIT=45; WINDOW=(); VIEW_JOB=
WORLD=nidar_airfield; RVIZ=false; QGC=; LIGHT=; SOFTWARE=; GPU=; NO_WINDOW=
for a in "$@"; do case "$a" in --rviz) RVIZ=true;; --light) LIGHT=1;; --qgc) QGC=1;; --no-window) NO_WINDOW=1;; --software) SOFTWARE=1;; --gpu) GPU=1;; -*) sed -n 2,10p "$0"; exit 1;; *) WORLD=$a;; esac; done
[ -f "sim/worlds/$WORLD.sdf" ] || die "no world '$WORLD'. There are: $(cd sim/worlds && echo *.sdf | sed 's/\.sdf//g')"
[ -x "$PX4_BUILD/bin/px4" ] && [ -x "$AGENT_DIR/bin/MicroXRCEAgent" ] && [ -d install/px4_msgs ] && [ -d install/nidar_sim ] ||
    die "the installation is not complete: run ./install.sh again, it goes on where it stopped"
source env.sh
mkdir -p logs; exec 9>logs/.lock
flock -n 9 || die "already running in another terminal"
pgrep -x px4 >/dev/null && die "another PX4 simulator is running. Close it first"
ss -Hlun 'sport = :8888' | grep -q . && die "port 8888 is in use: another agent is running. Close it first"

PIDS=(); SIM=()
alive() { pgrep -g "$1" >/dev/null; }
end() {     # stop these process groups, politely first
    local s p n
    for s in INT TERM KILL; do
        for p in "$@"; do kill -$s -- "-$p" 2>/dev/null; done
        for _ in 1 2 3 4 5; do n=0; for p in "$@"; do alive "$p" && n=1; done; [ $n = 0 ] && return; sleep 1; done
    done
}
stop() { trap - EXIT; [ -z "$VIEW_JOB" ] || kill "$VIEW_JOB" 2>/dev/null; trap '' INT TERM HUP; echo "stopping"; end "${SIM[@]}" "${PIDS[@]}"; }
trap stop EXIT; trap 'exit 130' INT TERM HUP
back() {    # back LOG LIST COMMAND: run it in the background, in its own process group
    local log=$1 var=$2; shift 2
    if [ "$1" = clean ]; then shift; clean_env; set -- "${CLEAN[@]}" "$@"; fi
    rm -f "logs/$log.log"      # a new file, not an emptied one: otherwise the log panes can miss the start
    setsid "$@" </dev/null >"logs/$log.log" 2>&1 9>&- & eval "$var+=($!)"
}

# The graphics of virtual machines (UTM, VMware, Parallels, VirtualBox) are too old for Gazebo's cameras, or crash. The processor can do it, too
if [ -z "$GPU" ] && is_vm; then SOFTWARE=1; LIGHT=1; fi
export QT_QPA_PLATFORM=xcb      # RViz and Gazebo don't draw their 3D picture under Wayland, Ubuntu's normal desktop
if [ -n "$SOFTWARE" ]; then
    # Gazebo first opens every graphics device through EGL, although it doesn't need them. With LIBGL_ALWAYS_SOFTWARE that crashes. So it finds none
    export LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa __EGL_VENDOR_LIBRARY_DIRS=/nonexistent
    unset __EGL_VENDOR_LIBRARY_FILENAMES __NV_PRIME_RENDER_OFFLOAD
    echo "graphics: drawn by the processor, without a graphics card${LIGHT:+. Smaller camera pictures}"
    WAIT=150; WINDOW=(nice -n 15)      # everything takes longer. The window only gets what the sensors leave
# Laptops with two GPUs: without this Gazebo renders the cameras on the slow one
elif nvidia-smi -L >/dev/null 2>&1; then
    export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia
    [ -f /usr/share/glvnd/egl_vendor.d/10_nvidia.json ] && export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json
elif [ -z "$LIGHT" ]; then echo "No working NVIDIA card. If the simulator is slow, use --light"
fi
export GZ_SIM_RESOURCE_PATH="$ROOT/sim/models:$ROOT/sim/worlds" GZ_SIM_SYSTEM_PLUGIN_PATH=
source "$PX4_BUILD/rootfs/gz_env.sh"
AIRFRAME=4550_gz_nidar_x500; MODEL=nidar_x500; MODEL_SDF="$ROOT/sim/models/$MODEL/model.sdf"
if [ -n "$LIGHT" ]; then python scripts/light_model.py "$MODEL_SDF" logs/light.sdf || exit 1; MODEL_SDF="$ROOT/logs/light.sdf"; else rm -f logs/light.sdf; fi
ln -sf "$ROOT/sim/airframes/$AIRFRAME" "$PX4_BUILD/etc/init.d-posix/airframes/$AIRFRAME"
read -r PX PY QZ QW VIEW < <(python scripts/world_pose.py "sim/worlds/$WORLD.json")

WORLD_SDF="sim/worlds/$WORLD.sdf"
if [ -n "$LIGHT" ]; then sed -E 's|<(cast_shadows)>(true\|1)<|<\1>false<|; s|<(shadows)>(true\|1)<|<\1>false<|' "$WORLD_SDF" >logs/world.sdf; WORLD_SDF=logs/world.sdf; fi

start_sim() {
    SIM=()
    back gazebo SIM clean gz sim --verbose=1 -r -s "$WORLD_SDF"
    for _ in $(seq 60); do clean gz topic -l 2>/dev/null | grep -q "^/world/$WORLD/clock" && break; sleep 0.5; done
    clean gz service -s "/world/$WORLD/create" --reqtype gz.msgs.EntityFactory --reptype gz.msgs.Boolean --timeout 10000 \
        --req "sdf_filename: \"$MODEL_SDF\", name: \"${MODEL}_0\", pose: {position: {x: $PX, y: $PY, z: 0.15}, orientation: {z: $QZ, w: $QW}}" \
        | grep -q true || { tail -5 logs/gazebo.log; return 1; }
    if [ -z "$NO_WINDOW" ]; then
        back gazebo_window SIM clean "${WINDOW[@]}" gz sim -g
        (for _ in $(seq 60); do clean gz service -l 2>/dev/null | grep -qx /gui/move_to/pose && break; sleep 1; done; sleep 2
         clean gz service -s /gui/move_to/pose --reqtype gz.msgs.GUICamera --reptype gz.msgs.Boolean --timeout 3000 --req "$VIEW") >/dev/null 2>&1 9>&- &
        VIEW_JOB=$!
    fi
    back px4 SIM clean env PX4_SYS_AUTOSTART="${AIRFRAME%%_*}" PX4_SIM_MODEL="gz_$MODEL" PX4_GZ_MODEL_NAME="${MODEL}_0" PX4_GZ_NO_FOLLOW=1 \
        sh -c "cd '$PX4_BUILD/rootfs' && exec ../bin/px4 -d"
}

echo "world: $WORLD"
# PX4 arms only while it hears a ground station
if [ -z "$QGC" ] && ! ss -Hlun 'sport = :14550' | grep -q .; then back ground_station PIDS python scripts/ground_station.py; fi
back agent PIDS MicroXRCEAgent udp4 -p 8888
READY=
for try in 1 2 3; do
    echo "starting Gazebo and PX4 ..."
    start_sim && python scripts/wait_for_px4.py "$WAIT" && { READY=1; break; }
    # PX4 1.17 sometimes gets stuck while starting: it runs, but never estimates a position
    [ $try = 3 ] || echo "PX4 gives no position: starting it again"
    end "${SIM[@]}"
done
[ -n "$READY" ] || die "PX4 gave no position in three tries. See logs/px4.log, logs/gazebo.log and logs/agent.log"
back sensors PIDS ros2 launch nidar_sim sensors.launch.py rviz:=$RVIZ
printf '\n\033[1;32mREADY\033[0m  In the pane below, or in another terminal:\n    source %s/env.sh\n    python %s/examples/hover.py\nCtrl+C here stops everything. Logs are in logs/\n' "$ROOT" "$ROOT"
while alive "${SIM[-1]}"; do sleep 2; done
die "PX4 stopped. See logs/px4.log"
