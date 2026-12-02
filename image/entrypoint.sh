#!/bin/sh
# PID 1 is tini. This script: host key on the PVC, sshd in the background, then
# a supervisor loop that keeps `claude remote-control` alive in tmux, once a human
# has logged in (see README, "First login").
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
# Skills come from the image, not the PVC: copy them at every start, so a skill
# change is a PR. Skills added by hand on the PVC are left alone.
mkdir -p "$HOME/.claude/skills"
cp -r /usr/local/share/claude-skills/. "$HOME/.claude/skills/"
# git over HTTPS to the IntegratedDynamic repos: the GitHub App mints a 1h token on
# each request (gh-app-git-credential.sh), so nothing long-lived is stored. Commits
# are attributed to the pod, not to a person.
git config --global credential.https://github.com.helper '!/usr/local/bin/gh-app-git-credential.sh'
git config --global user.name "claude-remote"
git config --global user.email "claude-remote@users.noreply.github.com"

/usr/sbin/sshd -D -e -f /etc/ssh-claude/sshd_config &
SSHD_PID=$!
trap 'kill $SSHD_PID 2>/dev/null || true' TERM INT

# Remote Control needs a subscription login, done by a human once over SSH
# (`claude`, then `/login`). Without it the pod just serves SSH. Each pod start
# is a new Remote Control session, named after the pod (hostname), unless
# RC_RESUME_SESSION_ID is set, in which case that session is reattached.
RC_ARGS="--name ${RC_NAME:-claude-pod} --permission-mode ${RC_PERMISSION_MODE:-auto}"
[ -n "${RC_RESUME_SESSION_ID:-}" ] && RC_ARGS="$RC_ARGS --session-id $RC_RESUME_SESSION_ID"
# Remote Control ties its session to the working directory: a new directory means
# a new session. One directory per pod start, so each start is its own session.
RC_DIR="$HOME/work/$(hostname)"
mkdir -p "$RC_DIR"
while kill -0 "$SSHD_PID" 2>/dev/null; do
  if [ -s "$HOME/.claude/.credentials.json" ] && ! tmux has-session -t rc 2>/dev/null; then
    tmux new-session -d -s rc -c "$RC_DIR" "claude remote-control $RC_ARGS"
  fi
  sleep 15
done
wait "$SSHD_PID"
