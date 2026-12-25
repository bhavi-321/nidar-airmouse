#!/usr/bin/env bash
# PX4's own commands while the simulator runs.   scripts/px4.sh param show EKF2_OF_CTRL    scripts/px4.sh commander status
source "$(dirname "$0")/common.sh"
[ $# -gt 0 ] || { sed -n 2p "$0"; exit 1; }
[ -x "$PX4_BUILD/bin/px4-$1" ] || die "PX4 has no command '$1'"
cd "$PX4_BUILD" && exec "bin/px4-$1" "${@:2}"
