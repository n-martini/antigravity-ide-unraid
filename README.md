# Antigravity IDE – Self-Hosted für Unraid (Docker + Selkies WebRTC)

Dieses Repository stellt ein produktionsreifes Docker-Image bereit, das die **Antigravity IDE** über einen flüssigen **Selkies WebRTC**-Desktop direkt im Browser verfügbar macht – speziell optimiert für **Unraid** (inkl. Community-Applications-Template, persistenter Entwickler-Runtimes und automatischer GHCR-Builds).

Technisch baut das Image auf `lscr.io/linuxserver/chrome:latest` (`--platform=linux/amd64`) auf und orientiert sich für das APT-Repository sowie das Wrapping von Antigravity und Chrome an [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity), verzichtet aber bewusst auf den Port-80/443-Certbot-Zwang und erweitert das Setup für den produktiven Entwickler-Alltag.

---

## Features

- **Sofort einsatzbereit im Browser:** Openbox + Selkies WebRTC (`3001` HTTPS für direkten LAN-Zugriff inkl. Clipboard-API, `3000` HTTP als Reverse-Proxy-Upstream).
- **Saubere Unraid-Persistenz:** Alle IDE-Daten, Extensions, Browser-Profile, Caches und über `mise`/`uv` installierte Runtimes liegen unter `/config` und überleben Container-Updates vollständig.
- **Deklarative Runtimes ohne Docker-Wissen:** `DEV_RUNTIMES="python@3.12,node@lts"` installiert und aktualisiert Sprachen idempotent beim Start via `mise` als User `abc`.
- **Ultra-schnelles Python-Tooling:** **`uv`** und **`uvx`** sind systemweit in `/usr/local/bin` vorinstalliert – sämtliche Python-Installationen, Tools und Caches liegen persistent unter `/config`.
- **Zusätzliche Systempakete:** Optional per `EXTRA_APT_PACKAGES` oder dauerhaft über `/config/apt-packages.txt`.
- **Stabile Docker-Wrapper:**
  - `wrapped-chrome` & `google-chrome-stable`-Wrapper erzwingen `--no-sandbox` und `--password-store=basic` (funktionierender OAuth-Login über `xdg-open`).
  - `wrapped-antigravity` räumt verwaiste Lockfiles nur auf, wenn keine Instanz mehr läuft, erkennt `/dev/dri` automatisch (Fallback auf Software-Rendering), prüft `/dev/shm` und öffnet direkt `/workspace`.
- **Deutsches Tastaturlayout & Zeitzone:** Unterstützt `TZ` (Default `Europe/Berlin`) und `KEYBOARD_LAYOUT` (z. B. `de`, `de:nodeadkeys`, `de,us`).
- **Native s6-overlay v3 Integration:** Überschreibt niemals `/custom-cont-init.d`, sodass du eigene Init-Skripte wie bei LinuxServer gewohnt weiterverwenden kannst.
- **Automatische Updates via GHCR:** GitHub Actions Workflow baut wöchentlich, bei Push auf `main` und bei Tags.

---

## Architektur & Persistente Pfade

```mermaid
flowchart LR
    Browser["Browser (HTTPS / WebRTC)"] -->|"Port 3001 (LAN)"| Nginx["Container nginx\n(HTTP 3000 / HTTPS 3001)"]
    RP["Reverse Proxy\n(NPM / SWAG / Traefik / Caddy)"] -->|"Port 3000 (HTTP + WS)"| Nginx
    Nginx --> Selkies["Selkies WebRTC\n(Openbox + Xvfb)"]
    Selkies --> IDE["wrapped-antigravity\n(/workspace)"]
    Selkies --> Chrome["wrapped-chrome\n(OAuth / Preview)"]
    Init["s6-overlay Init\n1. setup · 2. apt · 3. runtimes"] --> Config["/config\n(Appdata & Runtimes)"]
    IDE --> Config
    IDE --> Workspace["/workspace\n(Projekte)"]
```

> **Hinweis zu `PIXELFLUX_WAYLAND`:** Das Image setzt standardmäßig `PIXELFLUX_WAYLAND=false`, damit der bewährte **Openbox + Xvfb + Selkies**-Stack läuft (volle Kompatibilität mit Rechtsklickmenü, `setxkbmap`, Clipboard und Electron). Bei Bedarf kannst du `PIXELFLUX_WAYLAND=true` explizit setzen (Autostart & Menü für `labwc` sind ebenfalls enthalten).

### Persistente Verzeichnisse unter `/config`

Alle folgenden Umgebungsvariablen werden über `/etc/profile.d/dev-env.sh` sowohl in Terminals (Login & Non-Login) als auch direkt für die Antigravity IDE exportiert:

| Variable | Persistenter Pfad | Inhalt |
| --- | --- | --- |
| `MISE_DATA_DIR` | `/config/.local/share/mise` | Installierte Runtimes & Shims (`shims/` ist im `PATH`) |
| `MISE_CONFIG_DIR` | `/config/.config/mise` | Globale `mise`-Konfiguration (`config.toml`) |
| `MISE_CACHE_DIR` | `/config/.cache/mise` | Download-Cache für `mise` |
| `UV_CACHE_DIR` | `/config/.cache/uv` | Paket-Cache für `uv` |
| `UV_PYTHON_INSTALL_DIR` | `/config/.local/share/uv/python` | Durch `uv` installierte Python-Interpreter |
| `UV_TOOL_DIR` | `/config/.local/share/uv/tools` | Mit `uv tool install` installierte CLI-Tools |
| `PIP_CACHE_DIR` | `/config/.cache/pip` | Paket-Cache für `pip` |
| `NPM_CONFIG_CACHE` | `/config/.cache/npm` | Paket-Cache für `npm` |
| `GOPATH` | `/config/.local/share/go` | Go-Workspace & Binaries (`bin/` im `PATH`) |
| `CARGO_HOME` | `/config/.local/share/cargo` | Cargo-Crates & Binaries (`bin/` im `PATH`) |
| `RUSTUP_HOME` | `/config/.local/share/rustup` | Rust-Toolchains |

Zusätzlich liegen dort:
- `/config/antigravity-data` – IDE-Einstellungen, Workspace-State, Anmeldedaten
- `/config/antigravity-extensions` – Installierte Extensions
- `/config/.antigravity/argv.json` – Enthält `"password-store": "basic"` gegen hängende Keyring-Dialoge
- `/config/.local/state/antigravity/launch.log` – Start- und Diagnose-Log von `wrapped-antigravity`
- `/config/apt-packages.txt` – Optional: eigene Liste persistenter APT-Pakete (ein Paket pro Zeile, `#` für Kommentare)

---

## Repository vorbereiten (GHCR)

Bevor du das Template auf Unraid nutzt, forke oder pushe dieses Repository zu deinem eigenen GitHub-Account:

1. Ersetze den Platzhalter `OWNER/REPO` in:
   - `Dockerfile` (`org.opencontainers.image.source`)
   - `unraid/antigravity.xml` (`<Repository>`, `<Support>`, `<Project>`)
   - `docker-compose.yml` (`image:`)
2. Aktiviere in GitHub unter **Settings → Actions → General → Workflow permissions** die Option **Read and write permissions**.
3. Nach dem ersten Push auf `main` baut `.github/workflows/build-and-push.yml` das Image und veröffentlicht es unter `ghcr.io/<dein-user>/<dein-repo>:latest`.
4. Falls das Package privat ist, stelle es in den GitHub-Package-Einstellungen auf **Public** oder hinterlege ein GHCR-Token auf Unraid.

---

## Schnellstart für Unraid

### 1. XML-Template einbinden

Kopiere [unraid/antigravity.xml](unraid/antigravity.xml) in den Unraid-Template-Ordner:

```bash
mkdir -p /boot/config/plugins/dockerMan/templates-user
curl -fsSL "https://raw.githubusercontent.com/n-martini/antigravity-ide-unraid/main/unraid/antigravity.xml" \
  -o /boot/config/plugins/dockerMan/templates-user/my-antigravity-ide.xml
```

Alternativ kannst du die Datei per SMB auf den Flash-Share kopieren (`\\TOWER\flash\config\plugins\dockerMan\templates-user\my-antigravity-ide.xml`).

### 2. Container in der Unraid-WebUI anlegen

1. Öffne **Docker → Add Container** und wähle im Dropdown **Template** den Eintrag **antigravity-ide**.
2. Prüfe folgende Felder:
   - **Repository:** `ghcr.io/n-martini/antigravity-ide-unraid:latest`
   - **Extra Parameters:** `--shm-size=2g` (bereits voreingestellt – wichtig für Electron/Chromium!)
   - **Appdata (`/config`):** `/mnt/user/appdata/antigravity`
   - **Workspace (`/workspace`):** `/mnt/user/projects`
   - **PUID / PGID:** `99` / `100` (Unraid-Standard `nobody:users`)
   - **DEV_RUNTIMES:** z. B. `python@3.12,node@lts` (oder `python@3.12,node@lts,go@latest`)
   - **KEYBOARD_LAYOUT:** `de`
   - **CUSTOM_USER / PASSWORD:** Für direkten Zugriff dringend setzen (leer lassen, wenn Authelia/Authentik o. Ä. vorgeschaltet ist).
3. Klicke auf **Apply**. Der erste Start dauert je nach `DEV_RUNTIMES` 1–3 Minuten; danach werden bereits installierte Versionen übersprungen und der Start erfolgt in Sekunden.
4. Öffne die IDE über **WebUI** (`https://<UNRAID-IP>:3001/`) oder im Reverse Proxy über Port `3000`.

---

## Schnellstart mit Docker Compose

Ideal für lokale Tests oder den **Unraid Docker Compose Manager**:

```bash
# Repository klonen & lokal bauen oder direkt GHCR-Image in docker-compose.yml verwenden
docker compose up -d
```

In [docker-compose.yml](docker-compose.yml) findest du zudem auskommentierte Beispielblöcke für:
- Intel/AMD iGPU (`/dev/dri` + `DRINODE`)
- NVIDIA GPU (`nvidia-container-toolkit`)
- Host-Docker-Steuerung (`/var/run/docker.sock`)

---

## Reverse Proxy (Nginx Proxy Manager & Co.)

> **Wichtiger Sicherheitshinweis:** Ohne vorgeschaltete Authentifizierung (Authelia, Authentik, Cloudflare Access, VPN/Tailscale) sollten **`CUSTOM_USER` und `PASSWORD` zwingend gesetzt** sein. Wenn du Authentifizierung im Reverse Proxy übernimmst, lasse `CUSTOM_USER` und `PASSWORD` leer, damit kein doppelter Login erscheint.

### Nginx Proxy Manager (NPM) – empfohlene Einrichtung

1. Lege einen neuen **Proxy Host** an:
   - **Domain Names:** z. B. `ide.example.com`
   - **Scheme:** `http`
   - **Forward Hostname / IP:** Unraid-IP oder Container-Name (`antigravity-ide`, falls im selben Docker-Netzwerk)
   - **Forward Port:** `3000`
   - **Websockets Support:** **AKTIVIEREN**
   - **Block Common Exploits:** Aktivieren
2. Tab **SSL**:
   - **SSL Certificate:** Let's Encrypt Zertifikat wählen
   - **Force SSL:** Aktivieren
   - **HTTP/2 Support:** Aktivieren
3. Tab **Advanced → Custom Nginx Configuration**:

```nginx
# Selkies WebRTC / WebSocket-Optimierungen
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

# Lange Timeouts, damit die IDE-Session nicht abbricht
proxy_read_timeout 3600s;
proxy_send_timeout 3600s;
proxy_connect_timeout 60s;
```

### SWAG / Traefik / Caddy

- Upstream ist immer **HTTP auf Port `3000`**.
- Stelle sicher, dass **WebSocket-Upgrades**, **`proxy_buffering off`** und **lange Read-/Send-Timeouts** (`3600s`) aktiv sind.
- Für HTTPS-Zugriff funktioniert die **Browser-Clipboard-API** sofort ohne Zertifikatswarnung.

---

## Runtimes & Tooling (`mise`, `uv`, APT, Docker CLI)

### 1. Runtimes deklarativ über `DEV_RUNTIMES`

In der ENV-Variable `DEV_RUNTIMES` gibst du kommagetrennte `tool@version`-Einträge an:

```text
python@3.12,node@lts,go@latest,rust@stable
```

- Der Container installiert fehlende Versionen beim Start als User `abc` nach `/config/.local/share/mise`.
- Bereits installierte und global aktive Versionen werden übersprungen.
- Auf `none` oder leer setzen, um die automatische Installation zu deaktivieren.

### 2. Manuell mit `mise` im IDE-Terminal arbeiten

```bash
# Verfügbare Versionen suchen
mise ls-remote python
mise ls-remote node

# Global installieren & aktivieren (persistent unter /config)
mise use -g python@3.13
mise use -g go@1.24

# Projektlokale Version (.mise.toml im Projektordner)
cd /workspace/mein-projekt
mise use node@22

# Installierte Runtimes anzeigen
mise ls
```

### 3. Python-Projekte & Tools mit `uv`

```bash
# Neues Projekt inkl. Virtual Environment anlegen
cd /workspace/mein-python-projekt
uv init
uv add fastapi uvicorn

# Klassisches venv + Pakete installieren
uv venv .venv
source .venv/bin/activate
uv pip install -r requirements.txt

# Script oder Tool isoliert ausführen / global installieren (persistent in /config/.local/share/uv)
uv run app.py
uv tool install ruff
```

> **IDE-Erkennung:** Da `/config/.local/share/mise/shims` und `/config/.local/bin` bereits im `PATH` von `wrapped-antigravity` liegen, erkennen Extensions (z. B. Python) die über `mise` und `uv` installierten Interpreter automatisch.

### 4. Zusätzliche Systempakete (APT)

Systempakete können Container-Updates auf zwei Wegen überleben:
1. Per ENV-Variable: `EXTRA_APT_PACKAGES="ffmpeg libgl1 graphviz"`
2. Dauerhaft per Datei `/config/apt-packages.txt`:
   ```text
   # Medien- & Grafik-Bibliotheken
   ffmpeg
   libgl1
   # Datenbank-Client
   postgresql-client
   ```

Bereits installierte Pakete werden bei jedem Neustart übersprungen.

### 5. Host-Docker aus dem IDE-Terminal steuern (optional)

Das Image enthält die `docker`-CLI (mit `START_DOCKER=false`, also ohne inneren Daemon). Wenn du `/var/run/docker.sock:/var/run/docker.sock` mountest, erkennt `init-antigravity-setup` die Gruppen-GID des Sockets automatisch und fügt den User `abc` der passenden Gruppe hinzu.

> **Sicherheitshinweis:** Ein gemounteter `docker.sock` entspricht effektiv Root-Rechten auf dem Unraid-Host. Nur aktivieren, wenn du es wirklich benötigst.

---

## Troubleshooting

### Browser-Warnung bei Port `3001` & Clipboard funktioniert nicht
- Port `3001` nutzt ein selbstsigniertes LinuxServer-Zertifikat. Beim ersten Aufruf im Browser auf **Erweitert → Weiter zu ...** klicken.
- Moderne Browser erlauben die **Clipboard-API** nur in einem *Secure Context* (`https://` oder `http://localhost`). Nutze daher im LAN Port **`3001` (HTTPS)** oder extern einen Reverse Proxy mit gültigem TLS-Zertifikat.

### IDE stürzt ab oder rendert weiße/schwarze Flächen (`--shm-size`)
- Stelle sicher, dass `--shm-size=2g` gesetzt ist (im Unraid-Template unter **Extra Parameters** bereits voreingestellt).
- Falls `/dev/shm` kleiner als 256 MB ist, aktiviert `wrapped-antigravity` automatisch `--disable-dev-shm-usage` und vermerkt dies in `/config/.local/state/antigravity/launch.log`.

### Deutsches Tastaturlayout (Umlaute, Z/Y, Sonderzeichen)
- Setze `KEYBOARD_LAYOUT=de` (optional mit Variante, z. B. `de:nodeadkeys`, oder mehreren Layouts `de,us`).
- Nach Änderung in einem laufenden Container kannst du es sofort im Terminal testen:
  ```bash
  KEYBOARD_LAYOUT=de /usr/bin/apply-keyboard-layout
  ```
- Prüfe auch in den Selkies-Seitenleisten-Einstellungen das Tastatur-Eingabemodus-Verhalten deines Browsers.

### GPU-Passthrough (`/dev/dri`)
- Für Intel/AMD iGPU in Unraid unter **GPU Device (`/dev/dri`)** den Wert `/dev/dri` eintragen und optional `DRINODE=/dev/dri/renderD128` setzen.
- `wrapped-antigravity` aktiviert Hardware-Rendering automatisch nur dann, wenn `/dev/dri/renderD*` oder `/dev/dri/card*` für den User `abc` les- und schreibbar ist. Andernfalls erfolgt ein sauberer Fallback auf `--disable-gpu` (SwiftShader).
- Wenn Hardware-Rendering Artefakte verursacht, kannst du mit `DISABLE_GPU=true` explizit Software-Rendering erzwingen.

### Berechtigungen auf `/workspace` (Unraid Shares)
- Das Init-Skript führt bewusst **kein rekursives `chown`** auf `/workspace` aus, um große Bestandsprojekte beim Start nicht zu blockieren oder Rechte anderer Apps zu verändern.
- Stelle sicher, dass `PUID=99` und `PGID=100` gesetzt sind und dein Share `/mnt/user/projects` für `nobody:users` beschreibbar ist.

### OAuth-Login in Antigravity öffnet keinen Browser oder hängt
- Alle Aufrufe von `/usr/bin/google-chrome-stable` werden automatisch über einen Wrapper mit `--no-sandbox --password-store=basic` ausgeführt.
- Falls ein hängender Keyring-Dialog erscheint, prüfe `/config/.antigravity/argv.json` (muss `"password-store": "basic"` enthalten).

### IDE neu starten / Lockfiles & Logs prüfen
- **Rechtsklick auf den Desktop → „Antigravity neu starten“** beendet hängende Prozesse sauber, bereinigt `SingletonLock`/`SingletonCookie`/`SingletonSocket` und startet die IDE neu.
- Diagnoselogs:
  - Container-/Init-Logs: `docker logs antigravity-ide`
  - IDE-Startlog: `/config/.local/state/antigravity/launch.log`

---

## Lizenz

MIT – siehe ursprüngliche Hinweise im Referenz-Projekt [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity).
