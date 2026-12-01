# service-claude-remote

Claude Code running in a pod of the platform cluster, for **Remote Control**
(drive it from claude.ai/code or the Claude app) with manual access through the
SSO. POC.

```
claude.ai / app ──(outbound HTTPS from the pod, subscription login)── Claude Code (tmux: remote-control)
                                                                            ▲
browser ─ authentik (SSO + group) ─ RAC outpost ──ssh :22 (key held by authentik)──┘  sshd, non-root
laptop ─ tailscale (headscale, OIDC authentik) ──ssh──────────── optional sidecar ──┘
```

Nothing listens outside the cluster: Remote Control is outbound-only, the
Service is ClusterIP, and a NetworkPolicy lets only the RAC outpost reach sshd.

| Path | What |
| --- | --- |
| `image/` | Dockerfile (Node 22 + `@anthropic-ai/claude-code` + sshd + tmux), unprivileged sshd, entrypoint |
| `chart/` | StatefulSet (PVC on `/home/claude` = the login survives restarts), Service, NetworkPolicy, optional tailscale sidecar |
| `authentik/rac.tf` | RAC provider, SSH endpoint, application, group binding, RAC outpost — to copy into infra `14-sso/managed` |

## Deploy (not wired yet)

1. Build/push the image (`docker build -t ghcr.io/integrateddynamic/service-claude-remote:0.1.0 image/`).
2. Make one SSH keypair. Private half → OpenBao → `TF_VAR_claude_ssh_private_key`
   of `14-sso/managed`; public half → Secret `claude-ssh-authorized`, key `authorized_keys`.
3. Add `authentik/rac.tf` to `14-sso/managed` (branch + PR in the infra repo).
4. Nothing in gitops to edit: the repo is named `service-*` and has `chart/Chart.yaml` on `main`, so the
   `service-repos` ApplicationSet (gitops `services/platform/service-repos`) deploys it as Application
   and namespace `service-claude-remote` (release name = repo name, hence the Service host
   `service-claude-remote.service-claude-remote.svc`).

## First login (yours)

Open the "Claude (SSH)" tile in authentik, then in the terminal:

```bash
claude            # /login → subscription account, finish in your browser
touch ~/.config/claude-remote/autostart
claude remote-control   # answer the one-time y/n, check it shows up in claude.ai/code, then Ctrl-C
```

From then on the entrypoint keeps `claude remote-control` alive in tmux session `rc`
(`tmux attach -t rc` to look at it).

## Open points to verify live

- **Headless login/refresh.** Public reports say the subscription OAuth token can
  expire after a few days and that `/login` wants a browser. Over RAC you paste the
  URL/code from a terminal, so it should work, but expect a periodic re-login.
- **Outpost labels.** `networkPolicy.sshFrom.podLabels` is a guess; check the pods
  authentik creates for the RAC outpost and fix it, or SSH will time out.
- **Outpost service connection.** `authentik_outpost.rac` needs a Kubernetes service
  connection; the embedded outpost does not serve RAC.
- **Private key in tfstate.** The key ends up in the `14-sso/managed` state (an
  encrypted Scaleway bucket) and in authentik's DB. It only opens a non-root shell in
  this pod, behind the NetworkPolicy.
- **Headscale path** (`tailscale.enabled`): also needs `tag:claude` in
  `headscale/chart/files/policy.hujson` (`tagOwners`, a `grants` and an `ssh` rule like
  the `tag:ci-debug` ones) and a tagged preauth key. Not required for the RAC path.
- The Claude account is a subscription: Anthropic's terms for long-running,
  unattended use of it are yours to check.
