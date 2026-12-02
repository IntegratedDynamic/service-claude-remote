#!/usr/bin/env node
// Prints a fresh GitHub App installation token (valid 1h) on stdout. The App
// credentials are mounted from the ExternalSecret `service-claude-remote-github-app`
// (app-id, installation-id, private-key). Nothing long-lived ends up in the env.
const fs = require("fs");
const crypto = require("crypto");

const dir = process.env.GITHUB_APP_DIR || "/etc/github-app";
const appId = fs.readFileSync(`${dir}/app-id`, "utf8").trim();
const installationId = fs.readFileSync(`${dir}/installation-id`, "utf8").trim();
const privateKey = fs.readFileSync(`${dir}/private-key`, "utf8");

const b64url = (buf) => Buffer.from(buf).toString("base64url");
const now = Math.floor(Date.now() / 1000);
const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
const payload = b64url(JSON.stringify({ iat: now - 60, exp: now + 540, iss: appId }));
const signature = crypto
  .sign("RSA-SHA256", Buffer.from(`${header}.${payload}`), privateKey)
  .toString("base64url");
const jwt = `${header}.${payload}.${signature}`;

(async () => {
  const res = await fetch(
    `https://api.github.com/app/installations/${installationId}/access_tokens`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${jwt}`,
        Accept: "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
      },
    },
  );
  const body = await res.json();
  if (!res.ok) {
    console.error(`github ${res.status}: ${body.message}`);
    process.exit(1);
  }
  process.stdout.write(body.token);
})().catch((err) => {
  console.error(err.message);
  process.exit(1);
});
