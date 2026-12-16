#!/usr/bin/env bash
# Verify: -c (start directory) is not format-expanded, so a # in a path needs
# no escaping, neither in tmux itself nor through a tmxu round trip.
source "$(dirname "$0")/lib.sh"

mkdir -p "$work/a#b"
want=$(cd "$work/a#b" && pwd -P)

tmux new-session -d -s hash -c "$work/a#b"
check "new-session -c keeps # literal" "$want" "$(paths hash)"

tmux new-window -d -t 'hash:' -c "$work/a#b"
check "new-window -c keeps # literal" "$want" "$(paths hash)"

"$bin" save-template -name=hash hash >/dev/null
"$bin" new-session -templ=hash -path="$work/a#b" hash2 >/dev/null
check "tmxu -path with # reaches every pane" "$want" "$(paths hash2)"
finish
