# To copy into the infrastructure repo's 14-sso/managed (it already declares
# data.authentik_flow.authorization and authentik_group.groups). Argument names
# were checked against the goauthentik/authentik ~> 2026.8 provider schema.
#
# Wiring:  browser -> authentik (SSO, group check) -> RAC outpost (guacd)
#          -> ssh claude@claude-remote.<ns>.svc:22 with a key only the outpost holds.
#
# New root variables needed (secret one arrives like oidc_client_secrets does,
# from OpenBao, via TF_VAR_*):
#   variable "claude_ssh_private_key" { type = string, sensitive = true }  # OpenSSH PEM
#   variable "claude_ssh_host"        { type = string, default = "service-claude-remote.service-claude-remote.svc.cluster.local" }
#   variable "claude_remote_groups"   { type = list(string), default = ["platform-admins"] }
#   variable "rac_outpost_service_connection_id" { type = string }  # authentik "Local Kubernetes Cluster" connection
# The matching PUBLIC key goes in the pod's `claude-ssh-authorized` Secret
# (key `authorized_keys`). Generate the pair once, e.g. with a tls_private_key in
# 11-secrets/openbao/managed, store both halves in OpenBao.

resource "authentik_provider_rac" "claude" {
  name               = "Claude (RAC)"
  authorization_flow = data.authentik_flow.authorization.id
  # A session dies after this much inactivity; the tmux/Claude process survives it.
  connection_expiry = "hours=8"
  settings = yamlencode({
    username      = "claude"
    "private-key" = var.claude_ssh_private_key
  })
}

resource "authentik_rac_endpoint" "claude" {
  name              = "claude-remote"
  protocol_provider = authentik_provider_rac.claude.id
  protocol          = "ssh"
  host              = "${var.claude_ssh_host}:22"
  maximum_connections = 2
}

resource "authentik_application" "claude" {
  name              = "Claude (SSH)"
  slug              = "claude-ssh"
  group             = "Platform"
  protocol_provider = authentik_provider_rac.claude.id
}

resource "authentik_policy_binding" "claude" {
  for_each = toset(var.claude_remote_groups)

  target = authentik_application.claude.uuid
  group  = authentik_group.groups[each.value].id
  order  = 0
}

# A RAC provider needs a RAC outpost: the embedded one only serves proxy
# providers. This one is deployed by authentik itself, through a Kubernetes
# service connection (create it once in the UI, "Local Kubernetes Cluster",
# or reference an existing one).
resource "authentik_outpost" "rac" {
  name               = "rac"
  type               = "rac"
  protocol_providers = [authentik_provider_rac.claude.id]
  service_connection = var.rac_outpost_service_connection_id
  config = jsonencode({
    kubernetes_namespace = "authentik"
    kubernetes_replicas  = 1
  })
}
