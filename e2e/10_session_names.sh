#!/usr/bin/env bash
# Session names with . and :.
#   .  is allowed; sessions are targeted as =NAME:
#   :  is rejected, because tmux cannot target it by name; restore validates
#      every saved name before it creates or kills anything.
source "$(dirname "$0")/lib.sh"

# exit code of a command as "ok" or "fails"
outcome() { if "$@" >/dev/null 2>&1; then echo ok; else echo fails; fi; }
names() { tmux list-sessions -F '#{session_name}' 2>/dev/null | sort | tr '\n' ' ' || true; }

# --- . ---------------------------------------------------------------------
tmux new-session -d -s 'a.b'
check "dump -session finds a session named a.b" "ok" "$(outcome "$bin" dump -session 'a.b')"

"$bin" save -yes >/dev/null
tmux kill-server
check "restore recreates a.b" "ok" "$(outcome "$bin" restore -yes)"
check "restored session is there" "a.b " "$(names)"
check "restore -force kills and recreates a.b" "ok" "$(outcome "$bin" restore -force -yes)"

tmux kill-server

# --- : ---------------------------------------------------------------------
check "new-session rejects a name with :" "fails" "$(outcome "$bin" new-session 'a:b')"
tmux kill-server 2>/dev/null || true

tmux new-session -d -s first
tmux new-session -d -s 'a:b'
"$bin" save -yes >/dev/null
tmux kill-server
# Fails today too, but only halfway: the window step breaks on =a:b:0 after
# `first` and a half-built a:b already exist.
check "restore fails on a saved name with :" "fails" "$(outcome "$bin" restore -yes)"
check "restore creates nothing when a name is rejected" "" "$(names)"
finish
