#!/usr/bin/env bash
# Verify: tmux reads a trailing ; on an argv word as a command separator, so a
# window name ending in ; loses it unless it is sent as \;.
# The first two checks pin the tmux behaviour; the xfail ones are the tmxu
# bug that follows from it (utils.Escape only doubles #).
source "$(dirname "$0")/lib.sh"

tmux new-session -d -s raw -n 'w;'
check "tmux: -n 'w;' loses the ;" "w" "$(tmux list-windows -t 'raw:' -F '#{window_name}')"

tmux rename-window -t 'raw:' 'r\;'
check "tmux: 'r\\;' keeps the ;" 'r;' "$(tmux list-windows -t 'raw:' -F '#{window_name}')"

tmux new-session -d -s src -n 'r\;'
"$bin" save-template -name=semi src >/dev/null
"$bin" new-session -templ=semi dst >/dev/null
xfail "tmxu: window name 'r;' survives a round trip" 'r;' "$(tmux list-windows -t 'dst:' -F '#{window_name}')"
# A pane title is <window>_<index>, so it never ends in ; itself: only the
# window name is affected.
finish
