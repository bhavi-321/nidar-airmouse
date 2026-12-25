# shellcheck shell=bash disable=SC2034
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; source "$ROOT/versions.env"
PX4_DIR="$ROOT/deps/PX4-Autopilot"; AGENT_SRC="$ROOT/deps/agent-src"; AGENT_DIR="$ROOT/deps/agent"
PX4_BUILD="$PX4_DIR/build/px4_sitl_default"
say() { printf '\n\033[1;34m== %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }
# Runs a command without the terminal's ROS settings: PX4 and Gazebo must not find ROS's own Gazebo libraries.
clean() { clean_env; "${CLEAN[@]}" "$@"; }
clean_env() {
    local v keep=()
    for v in HOME USER LOGNAME LANG TERM DISPLAY WAYLAND_DISPLAY XAUTHORITY XDG_RUNTIME_DIR XDG_SESSION_TYPE DBUS_SESSION_BUS_ADDRESS \
             http_proxy https_proxy no_proxy "${!GZ_@}" "${!PX4_@}" "${!__NV_@}" "${!__GLX_@}" "${!__EGL_@}"; do
        [ -n "${!v}" ] && keep+=("$v=${!v}")
    done
    CLEAN=(env -i "${keep[@]}" PATH="$ROOT/.venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" PYTHONNOUSERSITE=1)
}
apt_missing() { grep -vE '^\s*(#|$)' "$ROOT/config/apt.txt" | while read -r p; do dpkg-query -W -f '${Status}' "$p" 2>/dev/null | grep -q "ok installed" || echo "$p"; done; }
