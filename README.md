# Antigravity IDE – Self-Hosted for Unraid

🌐 **English** | [Deutsch](README.de.md)

A production-ready Docker image that runs the **Antigravity IDE** in your browser via **Selkies WebRTC** (Openbox) — specifically optimized for **Unraid** with persistent developer runtimes and automatic GHCR builds.

Built on `lscr.io/linuxserver/chrome:latest` (`--platform=linux/amd64`) and inspired by [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity) for the Antigravity APT setup and Chrome wrapping, without requiring built-in Certbot on ports 80/443.

---

## Key Features

- **Browser-accessible IDE:** Openbox + Selkies WebRTC (`3001` HTTPS for direct LAN access with Clipboard API, `3000` HTTP for reverse proxies).
- **Unraid-ready defaults:** `PUID=99`, `PGID=100`, `--shm-size=2g`, no recursive `chown` over `/workspace`.
- **Persistent runtimes (`mise` & `uv`):** All SDKs, virtual environments, extensions, browser data, and caches live under `/config` and survive container updates.
- **Declarative setup:** Install languages via `DEV_RUNTIMES="python@3.12,node@lts"` and extra packages via `EXTRA_APT_PACKAGES` or `/config/apt-packages.txt`.
- **Stable Docker wrappers:** `--no-sandbox` + `"password-store": "basic"` for reliable OAuth logins via Chrome, single-entrypoint wrapper routing, `files.simpleDialog.enable` + GTK/D-Bus hardening against folder-dialog freezes, safe `IDE_GPU=off` default, graceful restart, lockfile cleanup, and `/dev/shm` safeguard.
- **Localization:** Supports `TZ` (default `Europe/Berlin`) and `KEYBOARD_LAYOUT` (e.g. `de`, `de:nodeadkeys`).
- **Automatic updates:** Weekly GitHub Actions builds published to `ghcr.io/n-martini/antigravity-ide-unraid:latest`.

---

## Quick Start

### Unraid (3 Steps)

1. Download the template in the Unraid console:
   ```bash
   mkdir -p /boot/config/plugins/dockerMan/templates-user
   curl -fsSL "https://raw.githubusercontent.com/n-martini/antigravity-ide-unraid/main/unraid/antigravity.xml" \
     -o /boot/config/plugins/dockerMan/templates-user/my-antigravity-ide.xml
   ```
2. Open **Docker → Add Container**, select the **`antigravity-ide`** template, review your paths/credentials, and click **Apply**.
3. Open **`https://<UNRAID-IP>:3001/`** in your browser.

👉 Full walkthrough: **[Unraid Quick Setup Guide](docs/UNRAID_QUICK_SETUP.md)** ([Deutsch](docs/UNRAID_QUICK_SETUP.de.md))

### Docker Compose

```bash
docker compose up -d
```

See [docker-compose.yml](docker-compose.yml) for all options (including commented examples for `/dev/dri`, NVIDIA GPUs, and `/var/run/docker.sock`).

---

## Documentation

| Guide | English | Deutsch |
| --- | --- | --- |
| **Unraid Quick Setup** | [docs/UNRAID_QUICK_SETUP.md](docs/UNRAID_QUICK_SETUP.md) | [docs/UNRAID_QUICK_SETUP.de.md](docs/UNRAID_QUICK_SETUP.de.md) |
| **Architecture, Reverse Proxy, Runtimes & Troubleshooting** | [docs/ADVANCED.md](docs/ADVANCED.md) | [docs/ADVANCED.de.md](docs/ADVANCED.de.md) |

---

## License

MIT — based on upstream conventions from [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity).
