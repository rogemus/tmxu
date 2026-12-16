#!/usr/bin/env bash
# Verify the tmux behaviours tmxu relies on: argv chains, quoting, new-window
# -k on a lone window, -T expansion, list-panes -a order, and session names
# with . or : (TODO: BUG, session names with . or :).
source "$(dirname "$0")/lib.sh"

# argv chain with ";" elements (what tmxu sends) runs every command.
tmux new-session -d -s chain \; new-window -d -n a \; new-window -d -n b
check "argv chain creates three windows" "3" "$(tmux list-windows -t 'chain:' | wc -l | tr -d ' ')"

# new-window -k on the only window replaces it instead of adding one.
tmux new-session -d -s only
first=$(tmux list-windows -t 'only:' -F '#{window_index}')
tmux new-window -k -d -t "=only:$first" -n z
check "new-window -k keeps a single window" "1:z" "$(tmux list-windows -t 'only:' -F '#{window_name}' | wc -l | tr -d ' '):$(tmux list-windows -t 'only:' -F '#{window_name}')"

# Names with ' and # survive a round trip (utils.Escape, argv has no shell).
tmux new-session -d -s q -n "it's"
tmux new-window -d -t 'q:' -n '##S'
"$bin" save-template -name=q q >/dev/null
"$bin" new-session -templ=q "it's" >/dev/null
check "window names ' and # survive a round trip" "$(tmux list-windows -t 'q:' -F '#{window_name}')" "$(tmux list-windows -t "=it's:" -F '#{window_name}')"
# The pane index follows pane-base-index, so only the prefix is fixed.
check "pane title keeps #S literal" "1" "$(tmux list-panes -s -t "=it's:" -F '#{pane_title}' | grep -c '^#S_')"

# list-panes -a is sorted by session name, not by creation order.
tmux new-session -d -s zz
tmux new-session -d -s aa
order=$(tmux list-panes -a -F '#{session_name}' | uniq | grep -E '^(aa|zz)$' | tr '\n' ' ')
check "list-panes -a orders sessions by name" "aa zz " "$order"

# . and : are accepted in a session name, but =name no longer targets it.
tmux new-session -d -s 'a.b'
tmux new-session -d -s 'a:b'
check "tmux keeps . in a session name" "a.b" "$(tmux list-sessions -F '#{session_name}' | grep '^a\.b$')"
check "tmux keeps : in a session name" "a:b" "$(tmux list-sessions -F '#{session_name}' | grep '^a:b$')"
rc=0
tmux has-session -t '=a.b' 2>/dev/null || rc=$?
xfail "has-session finds a session named a.b" "0" "$rc"
rc=0
tmux has-session -t '=a:b' 2>/dev/null || rc=$?
xfail "has-session finds a session named a:b" "0" "$rc"
finish
