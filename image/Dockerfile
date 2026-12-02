# Claude Code + sshd + tmux, as a non-root user. Meant to run in a pod whose
# /home/claude is a PersistentVolume: the subscription login (~/.claude*) lives there.
FROM node:22-bookworm-slim

ARG CLAUDE_CODE_VERSION=latest

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      openssh-server tmux git curl ca-certificates tini less procps \
 && rm -rf /var/lib/apt/lists/* \
 && npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
 && npm cache clean --force

# uid 1000 already exists as `node` in this base image: rename it.
RUN usermod -l claude -d /home/claude -m node \
 && groupmod -n claude node \
 && mkdir -p /etc/ssh-claude /run/sshd \
 && chown claude:claude /etc/ssh-claude

COPY sshd_config /etc/ssh-claude/sshd_config
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY gh-app-token.js /usr/local/bin/gh-app-token.js
COPY gh-app-git-credential.sh /usr/local/bin/gh-app-git-credential.sh
# Managed settings: the permission policy, versioned here. Root-owned, outside the
# PVC, so user settings cannot override it.
RUN mkdir -p /etc/claude-code
COPY managed-settings.json /etc/claude-code/managed-settings.json
# Managed memory: the description of this environment and of the worker role.
COPY CLAUDE.md /etc/claude-code/CLAUDE.md
RUN chmod 0755 /usr/local/bin/entrypoint.sh /usr/local/bin/gh-app-token.js /usr/local/bin/gh-app-git-credential.sh
# kubectl, pinned and checked, for the Kubernetes MCP server (read-only through RBAC).
ARG KUBECTL_VERSION=v1.35.10
ARG KUBECTL_SHA256=c49a28f1f4efc4d475ed05f47f2ce8e563bf7bef69ed77fe1b924ea6d83b6327
RUN curl -fsSL -o /usr/local/bin/kubectl https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl \
 && echo "${KUBECTL_SHA256}  /usr/local/bin/kubectl" | sha256sum -c - \
 && chmod 0755 /usr/local/bin/kubectl
# MCP server for Kubernetes, pinned. Managed MCP config: which servers exist here.
RUN npm install -g mcp-server-kubernetes@4.2.3 && npm cache clean --force
COPY mcp.json /etc/claude-code/managed-mcp.json

USER claude
WORKDIR /home/claude
EXPOSE 2222
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
