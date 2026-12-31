#!/usr/bin/env bash
# Starts the simulation in tmux panes, with the logs live beside it. All options are in start_config.sh:
#   scripts/start.sh [WORLD] [--rviz] [--light] [--qgc] [--no-window] [--software | --gpu]
source "$(dirname "$0")/common.sh"; cd "$ROOT" || exit 1
command -v tmux >/dev/null || die "tmux is missing: run ./install.sh"
unset TMUX
t() { tmux -L nidar "$@"; }        # our own tmux server: it always starts with this terminal's settings
if t has-session 2>/dev/null; then
    [ $# = 0 ] || die "already running. Look at it with scripts/start.sh, without options"
    exec tmux -L nidar attach
fi
new() { local name=$1 id; shift; id=$(t "$@") || exit 1; t set -p -t "$id" @name "$name"; echo "$id"; }
P=(-P -F '#{pane_id}' -c "$ROOT")
log() { echo "exec tail -n 0 -F 'logs/$1.log' 2>/dev/null"; }
MAIN="trap : INT; $(printf '%q ' scripts/start_config.sh "$@"); echo; read -rp 'Stopped. Press Enter to close '; tmux kill-server"

PX4=$(new PX4 start-server \; set -g mouse on \; set -g history-limit 20000 \; set -g pane-border-status top \; \
    set -g pane-border-format ' #{@name} ' \; new-session -d -x "$(tput cols)" -y "$(tput lines)" -n sim "${P[@]}" "$(log px4)") || exit 1
new sensors split-window -v -t "$PX4" "${P[@]}" "$(log sensors)" >/dev/null
AGENT=$(new agent new-window -d -n more "${P[@]}" "$(log agent)")
new Gazebo split-window -v -t "$AGENT" "${P[@]}" "$(log gazebo)" >/dev/null
SH=$(new "your commands" split-window -hbf -t "$PX4" "${P[@]}")
t send-keys -t "$SH" 'source env.sh' Enter
new "simulator (Ctrl+C here stops everything)" split-window -vb -t "$SH" "${P[@]}" bash -c "$MAIN" >/dev/null
exec tmux -L nidar attach
