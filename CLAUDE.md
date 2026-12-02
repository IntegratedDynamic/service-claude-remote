# CLAUDE.md

This file guides Claude Code when working in this repository. The environment
description for pod sessions is in `image/CLAUDE.md`, which is copied into the image.

## What this repo is

The configuration of the `service-claude-remote` pods on the staging cluster: a
Deployment (`chart/`) and the image they run (`image/`). This repo is the source of
truth for those pods.

## Working rules

- One change per branch and per PR. Branch names: `feat/...`, `fix/...`, `docs/...`,
  `probe/...` for end-to-end tests (delete after review).
- Never merge, and never approve, your own PR. Main requires an approval.
- Any change to what the pod can do (tools, permissions, skills, MCP, environment)
  goes through this repo, not through a manual edit on a running pod.
- The image is rebuilt by `.github/workflows/image.yml` on push to `main`. The pod
  picks up a new image only on restart.

## Map

- `chart/templates/deployment.yaml`: the pod, its env, its mounts.
- `chart/templates/pvc.yaml`: the state volume (login, host key). Do not delete it.
- `chart/templates/github-app*.yaml`: the App credentials, read through the
  namespaced `openbao-app` SecretStore (role `service-claude-remote`, infra repo).
- `chart/values.yaml`: `remoteControl.permissionMode`, `resumeSessionId`, and the
  GitHub App settings.
- `image/entrypoint.sh`: starts sshd and the Remote Control session in tmux.
- `image/managed-settings.json`: permission policy, copied to `/etc/claude-code/`.
- `image/gh-app-token.js`, `image/gh-app-git-credential.sh`: App token and git helper.
  `serve` mode runs in the `gh-app-token` sidecar, the only container that mounts the
  App secret; the claude container gets tokens from it over `/run/gh-app/token.sock`.
