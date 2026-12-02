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
# Managed MCP config: the servers available to the sessions (Grafana, #32).
COPY mcp.json /etc/claude-code/managed-mcp.json
# Skills of the sessions (image/skills), installed into ~/.claude/skills by the entrypoint.
COPY skills /usr/local/share/claude-skills
# Managed memory: the description of this environment and of the worker role.
COPY CLAUDE.md /etc/claude-code/CLAUDE.md
# Grafana MCP server (read-only through the Viewer token, see #32): pinned release,
# archive checked before extraction.
ARG MCP_GRAFANA_VERSION=2.4.0
ARG MCP_GRAFANA_SHA256=6758ec29de0c300f662a4c74682048e7ab34722515296095928dd0d9c9bfc01f
RUN curl -fsSL -o /tmp/mcp-grafana.tar.gz https://github.com/grafana/mcp-grafana/releases/download/v${MCP_GRAFANA_VERSION}/mcp-grafana_Linux_x86_64.tar.gz \
 && echo "${MCP_GRAFANA_SHA256}  /tmp/mcp-grafana.tar.gz" | sha256sum -c - \
 && tar -xzf /tmp/mcp-grafana.tar.gz -C /usr/local/bin mcp-grafana \
 && rm /tmp/mcp-grafana.tar.gz \
 && chmod 0755 /usr/local/bin/mcp-grafana
RUN chmod 0755 /usr/local/bin/entrypoint.sh /usr/local/bin/gh-app-token.js /usr/local/bin/gh-app-git-credential.sh

USER claude
WORKDIR /home/claude
EXPOSE 2222
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
