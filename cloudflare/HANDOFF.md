# Niko Kadi — Cloudflare Handoff

This repo is private. Credentials for the Cloudflare account are in `cloudflare/CREDENTIALS.txt`.

## Credentials

Set these in PowerShell before running `wrangler`:

```powershell
$env:CLOUDFLARE_API_TOKEN = "<from cloudflare/CREDENTIALS.txt>"
$env:CLOUDFLARE_ACCOUNT_ID = "833a292e260425ae8e26f0dc02fe232a"
wrangler whoami
```

See `cloudflare/CREDENTIALS.txt` for the token, account ID, and Worker `API_KEY`.

## Current state

- Worker **`kadi-relay`** is already deployed at:
  https://kadi-relay.walterkibe7.workers.dev
- Worker secret **`API_KEY`** is already set. Do not delete or overwrite it unless asked.
- **R2 is NOT enabled on the account yet** (`code 10042` — Cloudflare requires billing info in the dashboard).
  - Bucket `kadi-data` does **not** exist yet.
  - The `KADI-DATA` R2 binding is configured in `wrangler.toml` but is **not deployed** yet.
  - `/health` currently returns:
    ```json
    {"ok":true,"service":"kadi-relay","r2":false,"apiKeyConfigured":true}
    ```
- Worker source/config is in `cloudflare/kadi-relay/`:
  - `wrangler.toml` — name `kadi-relay`, binding `KADI-DATA` -> bucket `kadi-data`
  - `src/index.js` — minimal Worker with `/health`

## Remaining work (once the account owner enables R2)

```powershell
cd cloudflare/kadi-relay
wrangler r2 bucket create kadi-data
wrangler deploy
```

Verify:

```powershell
wrangler r2 bucket list
wrangler secret list --name kadi-relay
Invoke-RestMethod https://kadi-relay.walterkibe7.workers.dev/health
```

Expected `/health` after R2 is enabled and the binding is deployed:

```json
{"ok":true,"service":"kadi-relay","r2":true,"apiKeyConfigured":true}
```

## Rules

- Keep this repo private; do not make it public while `cloudflare/CREDENTIALS.txt` is present.
- Do not reset/revert unrelated dirty files (`Kadi.apk`, `Kadi.apk.idsig`).
- After finishing the handoff, revoke the Cloudflare API token in the Cloudflare dashboard and delete `cloudflare/CREDENTIALS.txt`.
