# Agentic workflow

How work is organised in this repo, between the management session(s) and the
worker sessions that run on the cluster (`claude-pod`).

## Roles

- **Management**: a human (the user), plus the management session. It decides what
  to do, creates the issues, delegates, reviews worker PRs, and merges them.
- **Worker**: a remote session on a pod. It takes one issue, makes one PR, and
  reports back with the PR URL, or the exact error and what it verified.

## Rules

1. **Every change has an issue first.** A commit or PR without an issue is a
   mistake to fix, not a shortcut. Issues are the long-term record.
2. **One issue, one branch, one PR.** Branch: `<type>/<issue>-<short-slug>`
   (`feat/12-…`, `fix/…`, `docs/19-…`). Commits and PR body reference the issue
   (`#12`), and the PR body says `Closes #12`.
3. **Workers never merge, approve, or push to `main`.** They open PRs with the GitHub
   App. Main requires an approval, and the App cannot approve its own PR.
4. **Management reviews every worker PR before merging it** (checklist below).
   Management merges its own PRs with admin rights only when the change is reviewed
   and a PR is the only way to get it in.
5. **Probes are temporary.** An end-to-end test PR is closed and its branch deleted
   once verified, and the issue records the result.
6. **Config lives here.** Anything that changes what a pod can do (chart, image,
   permissions, skills, MCP, tools) goes through a PR here. Nothing is installed by hand
   in a running pod.
7. **Secrets never appear** in a PR, a commit, an issue, or a message: not tokens, not
   keys, not the content of `/etc/github-app`.

## Review checklist (management)

- Scope: the diff matches the issue, and nothing else changed.
- Claims: each statement in a README or a comment is backed by the code (file and line).
- Permissions: no broader permission, no new allow rule, no deny removed
  (`image/managed-settings.json`).
- Secrets: no value, no path that prints a secret.
- Deployment: if the image changes, a rebuild and a pod restart are needed, and that is
  said in the PR.
- CI: image build and chart lint pass.
- Then merge, close the issue if the PR closes it, and comment the result.

## Feedback loop

After each merge, management checks the result on the cluster (ArgoCD app healthy, pod
running with the new image, behaviour verified) and writes it in the issue. A finding
that is not fixed yet becomes a new issue, linked to the one it came from.
