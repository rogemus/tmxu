#!/usr/bin/env bash
# Verify the \x1f field separator (lineSafeSeparator): tmux prints it raw,
# refuses it (and a newline) in session and window names, but does print a
# newline in a pane path raw, which makes `tmxu save` fail loudly (TODO:
# decision about pane paths containing \n).
source "$(dirname "$0")/lib.sh"

tmux new-session -d -s s1
id=$(tmux list-sessions -F '#{session_id}')
check "list-sessions -F prints \\x1f raw" $'s1\x1f'"$id" "$(tmux list-sessions -F $'#{session_name}\x1f#{session_id}')"

rc=0
tmux new-session -d -s $'a\x1fb' 2>/dev/null || rc=$?
check "tmux refuses \\x1f in a session name" "1" "$rc"

rc=0
tmux new-window -d -t 's1:' -n $'w\nx' 2>/dev/null || rc=$?
check "tmux refuses a newline in a window name" "1" "$rc"

dir="$work/p"$'\n'"q"
mkdir "$dir"
tmux new-session -d -s nl -c "$dir"
# The path continues on the next row, so one row ends in /p (the real path is
# under /private on macOS, hence no $work prefix).
rows=$(tmux list-panes -a -F '#{pane_current_path}' | grep -c '/p$' || true)
check "a newline in a pane path is printed raw (splits the row)" "1" "$rows"

rc=0
"$bin" save -yes >/dev/null 2>&1 || rc=$?
check "save fails loudly on a pane path with a newline" "1" "$rc"
finish
