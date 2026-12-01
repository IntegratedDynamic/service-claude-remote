#!/bin/sh
# PID 1 is tini. This script: host key on the PVC, sshd in the background, then
# a supervisor loop that keeps `claude remote-control` alive in tmux — but only
# once a human has logged in and opted in (see README, "First login").
set -eu

HOME=/home/claude
export HOME

# Host key persists on the PVC so clients (and the authentik RAC endpoint) do not
# see a new fingerprint at every restart.
mkdir -p "$HOME/.ssh-host" "$HOME/.config/claude-remote"
chmod 700 "$HOME/.ssh-host"
[ -f "$HOME/.ssh-host/ssh_host_ed25519_key" ] || \
  ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh-host/ssh_host_ed25519_key"
# At EVERY start, not only after generation: the pod's fsGroup makes the kubelet
# re-apply group-write on the whole volume at each mount, and sshd refuses a private
# host key that is not 0600 ("Permissions 0660 ... are too open", seen live after the
# first restart). We own the file, so the chmod is allowed.
chmod 600 "$HOME/.ssh-host/ssh_host_ed25519_key"
chmod 644 "$HOME/.ssh-host/ssh_host_ed25519_key.pub"

# The shell an SSH session gets is a login shell: hand it the pod env it needs.
cat > "$HOME/.profile" <<'EOF'
export PATH="/usr/local/bin:$PATH"
cd "$HOME/work" 2>/dev/null || true
EOF
mkdir -p "$HOME/work"

/usr/sbin/sshd -D -e -f /etc/ssh-claude/sshd_config &
SSHD_PID=$!
trap 'kill $SSHD_PID 2>/dev/null || true' TERM INT

# Remote Control needs (1) a subscription login, done by a human once, and (2)
# the opt-in flag below. Without both, the pod just serves SSH.
AUTOSTART="$HOME/.config/claude-remote/autostart"
while kill -0 "$SSHD_PID" 2>/dev/null; do
  if [ -f "$AUTOSTART" ] && [ -s "$HOME/.claude/.credentials.json" ] \
     && ! tmux has-session -t rc 2>/dev/null; then
    tmux new-session -d -s rc -c "$HOME/work" \
      "claude remote-control --name \"${RC_NAME:-claude-pod}\""
  fi
  sleep 15
done
wait "$SSHD_PID"
