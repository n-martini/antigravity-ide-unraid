# Advanced Documentation

🌐 **English** | [Deutsch](ADVANCED.de.md) · [← Back to README](../README.md) · [Unraid Quick Setup](UNRAID_QUICK_SETUP.md)

Detailed technical reference for architecture, persistent paths, reverse proxies, developer runtimes, GPU passthrough, troubleshooting, and custom GHCR builds.

## Contents

1. [Architecture](#architecture)
2. [Persistent Paths & Environment Variables](#persistent-paths--environment-variables)
3. [Reverse Proxy (Nginx Proxy Manager & Others)](#reverse-proxy-nginx-proxy-manager--others)
4. [Developer Runtimes & Tooling (`mise`, `uv`, APT, Docker CLI)](#developer-runtimes--tooling-mise-uv-apt-docker-cli)
5. [GPU Passthrough (`/dev/dri` & NVIDIA)](#gpu-passthrough-devdri--nvidia)
6. [Troubleshooting](#troubleshooting)
7. [Forking & Custom GHCR Builds](#forking--custom-ghcr-builds)

---

## Architecture

```mermaid
flowchart LR
    Browser["Browser (HTTPS / WebRTC)"] -->|"Port 3001 (LAN)"| Nginx["Container nginx\n(HTTP 3000 / HTTPS 3001)"]
    RP["Reverse Proxy\n(NPM / SWAG / Traefik / Caddy)"] -->|"Port 3000 (HTTP + WS)"| Nginx
    Nginx --> Selkies["Selkies WebRTC\n(Openbox + Xvfb)"]
    Selkies --> IDE["wrapped-antigravity\n(IDE 2.x · /opt/antigravity-ide)"]
    Selkies --> Chrome["wrapped-chrome\n(OAuth / Preview)"]
    Init["s6-overlay Init\n1. update · 2. setup · 3. apt · 4. runtimes"] --> Config["/config\n(Appdata & Runtimes)"]
    IDE --> Config
    IDE --> Workspace["/workspace\n(Projects)"]
```

- **Latest Antigravity IDE 2.x source & auto-update:** Fetched directly from the official Linux x64 `.tar.gz` on `https://antigravity.google/download/` into `/opt/antigravity-ide` (active release URL/version recorded in `/opt/antigravity-ide/.antigravity-release`), automatically checked and atomically updated on every container start (`AUTO_UPDATE_IDE=true`), and tracked daily by GitHub Actions for GHCR `:latest`. The deprecated legacy 1.x APT repository is no longer used.
- **s6-overlay v3 integration:** Custom init services run cleanly between `init-config` and `init-config-end` (`init-antigravity-update` → `init-antigravity-setup` → `init-antigravity-apt` → `init-antigravity-runtimes`). User mounts on `/custom-cont-init.d` are never overwritten.
- **Note on `PIXELFLUX_WAYLAND`:** The image defaults to `PIXELFLUX_WAYLAND=false` so the proven **Openbox + Xvfb + Selkies** stack runs (full support for right-click menu, `setxkbmap`, clipboard, and Electron stability). You can opt in to `PIXELFLUX_WAYLAND=true` (`labwc` autostart and menu configs are included).
- **`START_DOCKER=false`:** Disables the base image's optional DinD daemon while keeping `docker-cli` ready for an optional host `/var/run/docker.sock` mount.

---

## Persistent Paths & Environment Variables

All paths below are exported via `/etc/profile.d/dev-env.sh` to both interactive/login terminals and the Antigravity IDE process itself:

| Variable | Persistent Path | Contents |
| --- | --- | --- |
| `MISE_DATA_DIR` | `/config/.local/share/mise` | Installed runtimes & shims (`shims/` is prepended to `PATH`) |
| `MISE_CONFIG_DIR` | `/config/.config/mise` | Global `mise` configuration (`config.toml`) |
| `MISE_CACHE_DIR` | `/config/.cache/mise` | Download cache for `mise` |
| `MISE_NOT_FOUND_AUTO_INSTALL` | `false` (default) | Prevents background runtime installs when opening projects with `.tool-versions` / `.python-version` |
| `UV_CACHE_DIR` | `/config/.cache/uv` | Package cache for `uv` |
| `UV_PYTHON_INSTALL_DIR` | `/config/.local/share/uv/python` | Python interpreters managed by `uv` |
| `UV_TOOL_DIR` | `/config/.local/share/uv/tools` | CLI tools installed via `uv tool install` |
| `PIP_CACHE_DIR` | `/config/.cache/pip` | Package cache for `pip` |
| `NPM_CONFIG_CACHE` | `/config/.cache/npm` | Package cache for `npm` |
| `GOPATH` | `/config/.local/share/go` | Go workspace & binaries (`bin/` in `PATH`) |
| `CARGO_HOME` | `/config/.local/share/cargo` | Cargo crates & binaries (`bin/` in `PATH`) |
| `RUSTUP_HOME` | `/config/.local/share/rustup` | Rust toolchains |

Additional persistent files under `/config`:
- `/config/antigravity-data` — IDE settings, workspace state, credentials
- `/config/antigravity-extensions` — Installed IDE extensions
- `/config/.antigravity-ide/argv.json` — Contains `"password-store": "basic"` and `"disable-chromium-sandbox": true` (path resolved dynamically from `/opt/antigravity-ide/resources/app/product.json` `dataFolderName`)
- `/config/antigravity-data/.migrated-v2` — One-time migration marker confirming legacy v1.x cache cleanup completed
- `/config/.local/state/antigravity/launch.log` — Startup and diagnostics log for `wrapped-antigravity`
- `/opt/antigravity-ide/.antigravity-release` — Tracks the currently active Antigravity IDE 2.x release URL/version (non-persistent, refreshed on build and auto-update)
- `/config/apt-packages.txt` — Optional persistent APT package list (one package per line, `#` for comments)

---

## Reverse Proxy (Nginx Proxy Manager & Others)

> **Security note:** If you do not use reverse-proxy authentication (Authelia, Authentik, Cloudflare Access, VPN/Tailscale), always set **`CUSTOM_USER` and `PASSWORD`**. If your reverse proxy handles authentication, leave them empty to avoid double login prompts.

### Nginx Proxy Manager (NPM)

1. Create a new **Proxy Host**:
   - **Domain Names:** e.g. `ide.example.com`
   - **Scheme:** `http`
   - **Forward Hostname / IP:** Unraid IP or container name (`antigravity-ide` on the same Docker network)
   - **Forward Port:** `3000`
   - **Websockets Support:** **ON**
   - **Block Common Exploits:** **ON**
2. **SSL** tab:
   - **SSL Certificate:** Select your Let's Encrypt certificate
   - **Force SSL:** **ON**
   - **HTTP/2 Support:** **ON**
3. **Advanced → Custom Nginx Configuration:**

```nginx
# Selkies WebRTC / WebSocket optimizations
client_max_body_size 100M;
proxy_buffering off;
proxy_request_buffering off;
proxy_http_version 1.1;

proxy_set_header Host $host;
proxy_set_header X-Real-IP $remote_addr;
proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto $scheme;
proxy_set_header Upgrade $http_upgrade;
proxy_set_header Connection "upgrade";

# Long timeouts so idle IDE sessions stay connected
proxy_read_timeout 3600s;
proxy_send_timeout 3600s;
proxy_connect_timeout 60s;
```

### SWAG / Traefik / Caddy

- Always proxy to **HTTP port `3000`**.
- Enable **WebSocket upgrades**, disable **proxy buffering**, and set long read/send timeouts (`3600s`).
- Accessing via trusted HTTPS enables the browser **Clipboard API** with no certificate warnings.

---

## Developer Runtimes & Tooling (`mise`, `uv`, APT, Docker CLI)

### 1. Declarative Runtimes via `DEV_RUNTIMES`

Pass a comma-separated list of `tool@version` specs:

```text
python@3.12,node@lts,go@latest,rust@stable
```

- Installed idempotently on container startup as user `abc` into `/config/.local/share/mise`.
- Already installed and globally active versions are skipped.
- Set to `none` (or leave empty) to skip runtime bootstrapping.

### 2. Managing Versions Manually with `mise`

```bash
# List available versions
mise ls-remote python
mise ls-remote node

# Install & set global default (persistent under /config)
mise use -g python@3.13
mise use -g go@1.24

# Pin project-local version (.mise.toml)
cd /workspace/my-project
mise use node@22

# Show installed runtimes
mise ls
```

### 3. Python Projects & Tools with `uv`

```bash
# Initialize a new project with virtual environment
cd /workspace/my-python-app
uv init
uv add fastapi uvicorn

# Classic venv workflow
uv venv .venv
source .venv/bin/activate
uv pip install -r requirements.txt

# Run scripts or install global CLI tools (persistent in /config/.local/share/uv)
uv run app.py
uv tool install ruff
```

> **IDE integration:** Because `/config/.local/share/mise/shims` and `/config/.local/bin` are in `wrapped-antigravity`'s `PATH`, extensions (such as Python) automatically detect interpreters installed via `mise` and `uv`.

### 4. Persistent System Packages (APT)

Survive container updates in either way:
1. Environment variable: `EXTRA_APT_PACKAGES="ffmpeg libgl1 graphviz"`
2. File `/config/apt-packages.txt`:
   ```text
   # Media & graphics libraries
   ffmpeg
   libgl1
   # Database client
   postgresql-client
   ```

Already installed packages are skipped on subsequent startups.

### 5. Optional Host Docker Socket

The container includes `docker-cli` (with `START_DOCKER=false`). If you mount `/var/run/docker.sock:/var/run/docker.sock`, `init-antigravity-setup` detects the socket's GID and adds user `abc` to a matching group automatically.

> **Security warning:** Mounting `docker.sock` effectively grants root-level control over the Docker host. Only enable this if you actually need it.

---

## GPU Passthrough (`/dev/dri` & NVIDIA)

- **Intel / AMD iGPU (Unraid):** Click **Add another Path, Port, Variable, Label or Device** → select **Config Type: `Device`** → enter `/dev/dri` (or add `--device=/dev/dri` to **Extra Parameters**), and optionally set `DRINODE=/dev/dri/renderD128` for Selkies hardware video encoding. *(Note: an empty `Type="Device"` field in Unraid templates causes `dockerMan` to pass `--device=''`, which is why it is not pre-populated in the XML.)*
- **IDE GPU mode (`IDE_GPU`):** Defaults to `auto` (enables hardware rendering only when `/dev/dri/render*` is readable and writable by user `abc`; otherwise automatically passes `--disable-gpu` for SwiftShader software rendering), independently of `DRINODE`. Set `IDE_GPU=off` to always force software rendering, or `IDE_GPU=on` to request hardware rendering explicitly (with automatic fallback if `/dev/dri/render*` is inaccessible).
- Legacy override: `DISABLE_GPU=true` always forces `--disable-gpu` regardless of `IDE_GPU`.
- **NVIDIA GPUs:** See the commented `deploy.resources.reservations.devices` block in [docker-compose.yml](../docker-compose.yml) (requires `nvidia-container-toolkit`).

---

## Troubleshooting

### Self-Signed HTTPS Warning & Clipboard Not Working
- Port `3001` uses a self-signed LinuxServer certificate — accept the warning on first visit.
- Browsers only allow the **Clipboard API** in a *Secure Context* (`https://` or `http://localhost`). Use port **`3001` (HTTPS)** on your LAN or a reverse proxy with a valid TLS certificate externally.

### Crashes, White or Black Screen (`--shm-size`)
- Ensure `--shm-size=2g` is configured (pre-set under **Extra Parameters** in the Unraid template).
- If `/dev/shm` is smaller than 256 MB, `wrapped-antigravity` automatically enables `--disable-dev-shm-usage` and logs a notice in `/config/.local/state/antigravity/launch.log`.

### Keyboard Layout Issues
- Set `KEYBOARD_LAYOUT=de` (or e.g. `de:nodeadkeys`, `de,us`).
- Test live inside a terminal:
  ```bash
  KEYBOARD_LAYOUT=de /usr/bin/apply-keyboard-layout
  ```
- Also check the keyboard input mode in the Selkies sidebar.

### `/workspace` Permissions on Unraid Shares
- `init-antigravity-setup` intentionally avoids recursive `chown` on `/workspace` so large existing projects are not stalled or altered.
- Make sure `PUID=99` and `PGID=100` are set and your share (e.g. `/mnt/user/projects`) is writable by `nobody:users`.

### OAuth Login Fails or Keyring Dialog Hangs
- All calls to `/usr/bin/google-chrome-stable` are wrapped with `--no-sandbox --password-store=basic`.
- Verify `/config/.antigravity-ide/argv.json` contains `"password-store": "basic"`.

### Unraid FUSE (`shfs`) & Host `inotify` Limits
- If `/config` resides on Unraid FUSE (`/mnt/user/...` backed by `fuse.shfs`), SQLite (`state.vscdb`) and LevelDB locking can stall when switching projects. Use an **Exclusive Share** (Cache-only `appdata`) or mount a direct pool path (e.g. `/mnt/cache/appdata/antigravity` if a pool named `cache` exists). `init-antigravity-setup` logs a warning on startup when FUSE is detected.
- On Unraid, `inotify` limits are shared across all containers running as UID `99` (`nobody`). If startup logs warn about low limits, raise them on the Unraid host (e.g. via the *Tips & Tweaks* plugin or `/boot/config/go`):
  ```bash
  sysctl -w fs.inotify.max_user_watches=524288 fs.inotify.max_user_instances=1024
  ```

### Restarting the IDE, Frozen Folder Dialog, Lockfiles & Logs
- By default, `/config/antigravity-data/User/settings.json` sets `"update.mode": "none"` (updates happen via Docker/GHCR image rebuilds), `"files.simpleDialog.enable": true` (replaces the native GTK/portal file and folder picker), `"files.dialog.defaultPath": "/workspace"`, `"window.dialogStyle": "custom"` (custom in-IDE message dialogs such as *Save Changes?*), `"window.openFoldersInNewWindow": "off"` (switches projects inside the same window), and extended `files.watcherExclude` rules. Existing JSON/JSONC `settings.json` files are merged safely per key on startup without overwriting your custom values.
- On autostart, `/workspace` is only passed on the very first run (when no `storage.json` exists yet) so Antigravity IDE 2.x restores your last project cleanly instead of opening duplicate windows.
- `wrapped-antigravity` also hardens GTK/D-Bus (`NO_AT_BRIDGE=1`, `GTK_A11Y=none`, `GTK_USE_PORTAL=0`, and `DBUS_SESSION_BUS_ADDRESS=disabled:` when no reachable session bus exists), and Openbox places dialog windows centered on top (`layer=above`, `focusNew=yes`). A **window list submenu** is included in the right-click desktop menu so hidden dialogs or windows can always be brought forward.
- All Antigravity entry points (custom `.desktop` files under `/usr/share/applications/` including OAuth URL handlers for `antigravity-ide://` and `antigravity://`, plus shims at `/usr/local/bin/antigravity` and `/usr/local/bin/antigravity-ide`) route through `/usr/bin/wrapped-antigravity` so a single profile and IPC socket are always used.
- Stale `SingletonLock` / `SingletonCookie` / `SingletonSocket` cleanup only runs once at container boot (in `init-antigravity-setup`) and after an explicit `--restart` / `--reset-workspace`, never during normal follow-up window launches.
- **Automatic updates (`AUTO_UPDATE_IDE=true`):** On every container start, `init-antigravity-update` runs `/usr/local/bin/antigravity-update` to check `https://antigravity.google/download/` and atomically replace `/opt/antigravity-ide` if a newer Linux x64 IDE 2.x build is available (clearing only `CachedData` and `Code Cache`; settings, extensions, login, and `/config/.local` stay untouched). If offline or download fails, startup continues with the installed version. Set `AUTO_UPDATE_IDE=false` to disable.
- **Manual on-demand update (running container):**
  ```bash
  docker exec antigravity-ide /usr/local/bin/antigravity-update --check-only
  docker exec antigravity-ide /usr/local/bin/antigravity-update --restart
  ```
- **Custom build pinning:** Pass `--build-arg ANTIGRAVITY_VERSION=<ver>-<build-id>` (or `ANTIGRAVITY_DOWNLOAD_URL=<url>`) when building locally, or trigger `workflow_dispatch` inputs in GitHub Actions.
- **Right-click on desktop → "Antigravity neu starten"** sends `SIGTERM` to the main process first (allowing up to 20s to close SQLite `state.vscdb` cleanly), cleans up remaining processes and lockfiles, and relaunches the IDE.
- **Right-click on desktop → "Antigravity zurücksetzen (Workspace)"** (or run from Unraid/host terminal) resets only the last opened workspace/session state while keeping login, extensions, `settings.json`, and `mise`/`uv` runtimes intact:
  ```bash
  docker exec -d -u abc -e DISPLAY=:1 antigravity-ide /usr/bin/ide-reset-workspace
  ```
- Logs:
  - Container/init logs: `docker logs antigravity-ide`
  - IDE launch log: `/config/.local/state/antigravity/launch.log`

---

## Forking & Custom GHCR Builds

If you fork this repository under your own GitHub account:

1. Replace `n-martini/antigravity-ide-unraid` with `<YOUR-USER>/<YOUR-REPO>` in:
   - [Dockerfile](../Dockerfile) (`org.opencontainers.image.source`)
   - [unraid/antigravity.xml](../unraid/antigravity.xml) (`<Repository>`, `<Support>`, `<Project>`)
   - [docker-compose.yml](../docker-compose.yml) (`image:`)
   - Download URLs in [UNRAID_QUICK_SETUP.md](UNRAID_QUICK_SETUP.md) / [UNRAID_QUICK_SETUP.de.md](UNRAID_QUICK_SETUP.de.md)
2. In GitHub: **Settings → Actions → General → Workflow permissions** → enable **Read and write permissions**.
3. Push to `main` — [build-and-push.yml](../.github/workflows/build-and-push.yml) validates all scripts/configs and pushes the image to GHCR. Scheduled runs check upstream daily at 04:00 UTC and rebuild automatically whenever a new Antigravity IDE 2.x version is published (plus weekly Monday baseimage rebuilds).
4. Set the created GitHub Package visibility to **Public** under **Package settings**.
