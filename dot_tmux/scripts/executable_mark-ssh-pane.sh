#!/bin/sh
# Mark the tmux pane as ssh until the ssh process exits, so smart-splits sends
# C-hjkl to the remote tmux. Enable per host in ~/.ssh/config:
#
#   Host devVM
#       PermitLocalCommand yes
#       LocalCommand ~/.tmux/scripts/mark-ssh-pane.sh
#       # optional, but nice.  Point to newest (homebrew) tmux
#       RemoteCommand /opt/homebrew/bin/tmux # (or linuxbrew)

[ -n "$TMUX_PANE" ] || exit 0

pid=$PPID
while [ "$pid" -gt 1 ] && [ "$(basename "$(ps -o comm= -p "$pid")")" != ssh ]; do
  pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
done
[ "$pid" -gt 1 ] || exit 0

tmux set -p -t "$TMUX_PANE" @pane-is-vim 1 \; set -p -t "$TMUX_PANE" @pane-is-ssh 1 \; refresh-client -S
(
  while kill -0 "$pid" 2>/dev/null; do sleep 1; done
  tmux set -pu -t "$TMUX_PANE" @pane-is-vim \; set -pu -t "$TMUX_PANE" @pane-is-ssh \; refresh-client -S
) </dev/null >/dev/null 2>&1 &
