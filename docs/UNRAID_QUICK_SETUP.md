# Unraid Quick Setup Guide

🌐 **English** | [Deutsch](UNRAID_QUICK_SETUP.de.md) · [← Back to README](../README.md)

Get the **latest official Antigravity IDE 2.x** running on Unraid in just a few minutes — always kept up to date automatically.

> **Prerequisite:** Make sure the GHCR package `ghcr.io/n-martini/antigravity-ide-unraid` is set to **Public** on GitHub (or configure GHCR credentials on Unraid).

---

## Step 1: Add the Unraid Template

Open the **Unraid Web Terminal** and download the template into the user template directory:

```bash
mkdir -p /boot/config/plugins/dockerMan/templates-user
curl -fsSL "https://raw.githubusercontent.com/n-martini/antigravity-ide-unraid/main/unraid/antigravity.xml" \
  -o /boot/config/plugins/dockerMan/templates-user/my-antigravity-ide.xml
```

*Alternative via SMB:* Download [`unraid/antigravity.xml`](../unraid/antigravity.xml) and copy it to:
`\\TOWER\flash\config\plugins\dockerMan\templates-user\my-antigravity-ide.xml`

---

## Step 2: Create the Container

1. Go to **Docker → Add Container**.
2. In the **Template** dropdown, select **`antigravity-ide`**.
3. Review the key settings:

| Field | Default | Notes |
| --- | --- | --- |
| **Repository** | `ghcr.io/n-martini/antigravity-ide-unraid:latest` | Pre-built **Antigravity IDE 2.x** image (daily upstream check + weekly baseimage rebuild) |
| **Extra Parameters** | `--shm-size=2g` | Required for stable Electron/Chromium rendering |
| **WebUI Port (HTTPS)** | `3001` | Direct LAN access (supports browser Clipboard API) |
| **WebUI Port (HTTP)** | `3000` | Upstream port for reverse proxies |
| **Appdata (`/config`)** | `/mnt/user/appdata/antigravity` | Persistent IDE data, extensions, runtimes & caches *(Exclusive Share / cache pool recommended)* |
| **Workspace (`/workspace`)** | `/mnt/user/projects` | Used on first launch & as default dialog path; restores last session afterwards |
| **AUTO_UPDATE_IDE** | `true` | Checks `antigravity.google` on every start & atomically updates to the latest IDE 2.x release |
| **PUID / PGID** | `99` / `100` | Standard Unraid `nobody:users` permissions |
| **DEV_RUNTIMES** | `python@3.12,node@lts` | Installed automatically via `mise` into `/config` |
| **KEYBOARD_LAYOUT** | `de` | Change if you use another layout (e.g. `us`, `de:nodeadkeys`) |
| **CUSTOM_USER / PASSWORD** | *(empty)* | Set both for direct access without reverse-proxy auth |

4. Click **Apply**.

---

## Step 3: Open the IDE

- The **first start** takes about **1–3 minutes** while `DEV_RUNTIMES` are downloaded into `/config`. Subsequent restarts automatically check for newer Antigravity IDE 2.x releases (~1s when already up to date).
- Click the container icon and choose **WebUI**, or open **`https://<UNRAID-IP>:3001/`**.
- Your browser will show a warning for the self-signed certificate — click **Advanced → Proceed** to continue. Using HTTPS (`3001`) ensures the **Clipboard API** works properly in the browser.

---

## Next Steps

Looking for reverse proxy configuration, custom runtimes (`mise` / `uv` / APT), GPU passthrough (`/dev/dri`), architecture details, or troubleshooting?

👉 See **[Advanced Guide (English)](ADVANCED.md)** ([Deutsch](ADVANCED.de.md))
