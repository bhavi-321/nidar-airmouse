#!/usr/bin/env bash
# Builds the ROS 2 packages in src/. Afterwards: source env.sh again.   scripts/build.sh [--packages-select NAME]
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT" || exit 1
source env.sh
# python -m colcon: the installed programs then use .venv's Python
MAKEFLAGS="-j${JOBS:-4}" python -m colcon build --symlink-install --parallel-workers 2 "$@"
