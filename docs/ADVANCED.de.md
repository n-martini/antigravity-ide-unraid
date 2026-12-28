# Erweiterte Dokumentation

🌐 [English](ADVANCED.md) | **Deutsch** · [← Zurück zur README](../README.de.md) · [Unraid Schnellstart](UNRAID_QUICK_SETUP.de.md)

Technische Referenz zu Architektur, persistenten Pfaden, Reverse Proxy, Entwickler-Runtimes, GPU-Passthrough, Troubleshooting und eigenen GHCR-Builds.

## Inhaltsverzeichnis

1. [Architektur](#architektur)
2. [Persistente Verzeichnisse & Umgebungsvariablen](#persistente-verzeichnisse--umgebungsvariablen)
3. [Reverse Proxy (Nginx Proxy Manager & Co.)](#reverse-proxy-nginx-proxy-manager--co)
4. [Entwickler-Runtimes & Tooling (`mise`, `uv`, APT, Docker CLI)](#entwickler-runtimes--tooling-mise-uv-apt-docker-cli)
5. [GPU-Passthrough (`/dev/dri` & NVIDIA)](#gpu-passthrough-devdri--nvidia)
6. [Troubleshooting](#troubleshooting)
7. [Eigenes Fork / GHCR-Build einrichten](#eigenes-fork--ghcr-build-einrichten)

---

## Architektur

```mermaid
flowchart LR
    Browser["Browser (HTTPS / WebRTC)"] -->|"Port 3001 (LAN)"| Nginx["Container nginx\n(HTTP 3000 / HTTPS 3001)"]
    RP["Reverse Proxy\n(NPM / SWAG / Traefik / Caddy)"] -->|"Port 3000 (HTTP + WS)"| Nginx
    Nginx --> Selkies["Selkies WebRTC\n(Openbox + Xvfb)"]
    Selkies --> IDE["wrapped-antigravity\n(IDE 2.x · /opt/antigravity-ide)"]
    Selkies --> Chrome["wrapped-chrome\n(OAuth / Preview)"]
    Init["s6-overlay Init\n1. update · 2. setup · 3. apt · 4. runtimes"] --> Config["/config\n(Appdata & Runtimes)"]
    IDE --> Config
    IDE --> Workspace["/workspace\n(Projekte)"]
```

- **Aktuelle Antigravity IDE 2.x & Auto-Update:** Wird direkt als offizielles Linux-x64-`.tar.gz` von `https://antigravity.google/download/` nach `/opt/antigravity-ide` installiert (aktive Release-URL/-Version in `/opt/antigravity-ide/.antigravity-release`), bei jedem Container-Start automatisch geprüft und atomar aktualisiert (`AUTO_UPDATE_IDE=true`) sowie täglich über GitHub Actions für GHCR `:latest` verfolgt. Das eingestellte Legacy-1.x-APT-Repository wird nicht mehr genutzt.
- **s6-overlay v3 Integration:** Eigene Init-Services laufen sauber zwischen `init-config` und `init-config-end` (`init-antigravity-update` → `init-antigravity-setup` → `init-antigravity-apt` → `init-antigravity-runtimes`). Nutzer-Mounts auf `/custom-cont-init.d` werden niemals überschrieben.
- **Hinweis zu `PIXELFLUX_WAYLAND`:** Standardmäßig ist `PIXELFLUX_WAYLAND=false` gesetzt, damit der bewährte **Openbox + Xvfb + Selkies**-Stack läuft (volle Kompatibilität mit Rechtsklickmenü, `setxkbmap`, Clipboard und Electron). Bei Bedarf kannst du `PIXELFLUX_WAYLAND=true` aktivieren (`labwc`-Autostart und Menü sind enthalten).
- **`START_DOCKER=false`:** Deaktiviert den optionalen DinD-Daemon aus dem Baseimage, während die `docker`-CLI für ein optional gemountetes `/var/run/docker.sock` bereitsteht.

---

## Persistente Verzeichnisse & Umgebungsvariablen

Alle folgenden Variablen werden über `/etc/profile.d/dev-env.sh` sowohl in Terminals (Login & Non-Login) als auch direkt für die Antigravity IDE exportiert:

| Variable | Persistenter Pfad | Inhalt |
| --- | --- | --- |
| `MISE_DATA_DIR` | `/config/.local/share/mise` | Installierte Runtimes & Shims (`shims/` ist im `PATH`) |
| `MISE_CONFIG_DIR` | `/config/.config/mise` | Globale `mise`-Konfiguration (`config.toml`) |
| `MISE_CACHE_DIR` | `/config/.cache/mise` | Download-Cache für `mise` |
| `MISE_NOT_FOUND_AUTO_INSTALL` | `false` (Standard) | Verhindert automatische Runtime-Installationen im Hintergrund beim Öffnen von Projekten mit `.tool-versions` / `.python-version` |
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
- `/config/.antigravity-ide/argv.json` – Enthält `"password-store": "basic"` und `"disable-chromium-sandbox": true` (Pfad dynamisch aus `/opt/antigravity-ide/resources/app/product.json` → `dataFolderName`)
- `/config/antigravity-data/.migrated-v2` – Einmaliger Migrationsmarker für die Bereinigung alter v1.x-Caches
- `/config/.local/state/antigravity/launch.log` – Start- und Diagnose-Log von `wrapped-antigravity`
- `/opt/antigravity-ide/.antigravity-release` – Aktuell aktive Antigravity-IDE-2.x-Release-URL/-Version (nicht persistent, wird bei Build & Auto-Update aktualisiert)
- `/config/apt-packages.txt` – Optional: eigene Liste persistenter APT-Pakete (ein Paket pro Zeile, `#` für Kommentare)

---

## Reverse Proxy (Nginx Proxy Manager & Co.)

> **Wichtiger Sicherheitshinweis:** Ohne vorgeschaltete Authentifizierung (Authelia, Authentik, Cloudflare Access, VPN/Tailscale) sollten **`CUSTOM_USER` und `PASSWORD` zwingend gesetzt** sein. Wenn Authentifizierung im Reverse Proxy erfolgt, lasse beide Felder leer, damit kein doppelter Login erscheint.

### Nginx Proxy Manager (NPM)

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
3. Tab **Advanced → Custom Nginx Configuration:**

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
- **WebSocket-Upgrades** aktivieren, **`proxy_buffering off`** setzen und lange Read-/Send-Timeouts (`3600s`) verwenden.
- Bei vertrauenswürdigem HTTPS funktioniert die **Browser-Clipboard-API** sofort ohne Zertifikatswarnung.

---

## Entwickler-Runtimes & Tooling (`mise`, `uv`, APT, Docker CLI)

### 1. Deklarative Runtimes über `DEV_RUNTIMES`

Kommagetrennte Liste aus `tool@version`-Einträgen:

```text
python@3.12,node@lts,go@latest,rust@stable
```

- Wird beim Start idempotent als User `abc` nach `/config/.local/share/mise` installiert.
- Bereits installierte und global aktive Versionen werden übersprungen.
- Auf `none` oder leer setzen, um die automatische Installation zu deaktivieren.

### 2. Manuell mit `mise` im IDE-Terminal arbeiten

```bash
# Verfügbare Versionen anzeigen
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

# Script ausführen oder CLI-Tool global installieren (persistent in /config/.local/share/uv)
uv run app.py
uv tool install ruff
```

> **IDE-Erkennung:** Da `/config/.local/share/mise/shims` und `/config/.local/bin` bereits im `PATH` von `wrapped-antigravity` liegen, erkennen Extensions (z. B. Python) die über `mise` und `uv` installierten Interpreter automatisch.

### 4. Zusätzliche Systempakete (APT)

Systempakete überleben Container-Updates auf zwei Wegen:
1. Per ENV-Variable: `EXTRA_APT_PACKAGES="ffmpeg libgl1 graphviz"`
2. Per Datei `/config/apt-packages.txt`:
   ```text
   # Medien- & Grafik-Bibliotheken
   ffmpeg
   libgl1
   # Datenbank-Client
   postgresql-client
   ```

Bereits installierte Pakete werden bei jedem Neustart übersprungen.

### 5. Optionaler Host-Docker-Socket

Das Image enthält die `docker`-CLI (mit `START_DOCKER=false`). Wenn `/var/run/docker.sock:/var/run/docker.sock` gemountet wird, erkennt `init-antigravity-setup` die Gruppen-GID automatisch und fügt den User `abc` der passenden Gruppe hinzu.

> **Sicherheitshinweis:** Ein gemounteter `docker.sock` entspricht effektiv Root-Rechten auf dem Unraid-Host. Nur aktivieren, wenn es wirklich benötigt wird.

---

## GPU-Passthrough (`/dev/dri` & NVIDIA)

- **Intel / AMD iGPU (Unraid):** Über **Add another Path, Port, Variable, Label or Device** → **Config Type: `Device`** → `/dev/dri` hinzufügen (oder `--device=/dev/dri` in **Extra Parameters** eintragen) und optional `DRINODE=/dev/dri/renderD128` für Selkies-Hardware-Encoding setzen. *(Hinweis: Ein leeres `Type="Device"`-Feld im XML führt bei Unraid `dockerMan` zu `--device=''` und ist deshalb bewusst nicht vorab im Template enthalten.)*
- **IDE GPU-Modus (`IDE_GPU`):** Standardmäßig `auto` (Hardware-Rendering nur wenn `/dev/dri/render*` für `abc` les- und schreibbar ist; sonst automatisch `--disable-gpu` / SwiftShader), unabhängig von `DRINODE`. Setze `IDE_GPU=off`, um Software-Rendering immer zu erzwingen, oder `IDE_GPU=on` (mit automatischem Fallback, falls `/dev/dri/render*` nicht erreichbar ist).
- Legacy-Override: Mit `DISABLE_GPU=true` lässt sich Software-Rendering unabhängig von `IDE_GPU` erzwingen.
- **NVIDIA GPU:** Siehe auskommentierten Block `deploy.resources.reservations.devices` in [docker-compose.yml](../docker-compose.yml) (`nvidia-container-toolkit` erforderlich).

---

## Troubleshooting

### Browser-Warnung bei Port `3001` & Clipboard funktioniert nicht
- Port `3001` nutzt ein selbstsigniertes LinuxServer-Zertifikat – beim ersten Aufruf im Browser auf **Erweitert → Weiter zu ...** klicken.
- Moderne Browser erlauben die **Clipboard-API** nur in einem *Secure Context* (`https://` oder `http://localhost`). Nutze daher im LAN Port **`3001` (HTTPS)** oder extern einen Reverse Proxy mit gültigem TLS-Zertifikat.

### Abstürze oder weiße/schwarze Flächen (`--shm-size`)
- Stelle sicher, dass `--shm-size=2g` gesetzt ist (im Unraid-Template unter **Extra Parameters** bereits voreingestellt).
- Falls `/dev/shm` kleiner als 256 MB ist, aktiviert `wrapped-antigravity` automatisch `--disable-dev-shm-usage` und protokolliert dies in `/config/.local/state/antigravity/launch.log`.

### Deutsches Tastaturlayout
- Setze `KEYBOARD_LAYOUT=de` (optional z. B. `de:nodeadkeys` oder `de,us`).
- Direkt im laufenden Terminal testen:
  ```bash
  KEYBOARD_LAYOUT=de /usr/bin/apply-keyboard-layout
  ```
- Prüfe bei Bedarf auch den Eingabemodus in der Selkies-Seitenleiste.

### Berechtigungen auf `/workspace` (Unraid Shares)
- Das Init-Skript führt bewusst **kein rekursives `chown`** auf `/workspace` aus, um große Bestandsprojekte beim Start nicht zu blockieren.
- Prüfe, dass `PUID=99` und `PGID=100` gesetzt sind und dein Share (z. B. `/mnt/user/projects`) für `nobody:users` beschreibbar ist.

### OAuth-Login öffnet keinen Browser oder Keyring hängt
- Alle Aufrufe von `/usr/bin/google-chrome-stable` werden automatisch über einen Wrapper mit `--no-sandbox --password-store=basic` ausgeführt.
- Prüfe, ob `/config/.antigravity-ide/argv.json` den Eintrag `"password-store": "basic"` enthält.

### Unraid FUSE (`shfs`) & Host-`inotify`-Limits
- Liegt `/config` auf Unraid FUSE (`/mnt/user/...` über `fuse.shfs`), kann SQLite- (`state.vscdb`) und LevelDB-Locking beim Projektwechsel hängen. Nutze ein **Exclusive Share** (Cache-only `appdata`) oder mounte direkt einen Pool-Pfad (z. B. `/mnt/cache/appdata/antigravity`, sofern ein Pool namens `cache` existiert). `init-antigravity-setup` gibt beim Start eine Warnung aus, wenn FUSE erkannt wird.
- Auf Unraid teilen sich alle Container mit UID `99` (`nobody`) dieselben `inotify`-Limits. Bei entsprechenden Warnungen im Startlog können die Limits auf dem Unraid-Host erhöht werden (z. B. per *Tips & Tweaks*-Plugin oder `/boot/config/go`):
  ```bash
  sysctl -w fs.inotify.max_user_watches=524288 fs.inotify.max_user_instances=1024
  ```

### IDE neu starten, eingefrorener Ordner-Dialog, Lockfiles & Logs
- Standardmäßig setzt `/config/antigravity-data/User/settings.json` `"update.mode": "none"` (Updates über Docker-/GHCR-Image-Rebuilds), `"files.simpleDialog.enable": true` (ersetzt den nativen GTK-/Portal-Datei- und Ordnerdialog), `"files.dialog.defaultPath": "/workspace"`, `"window.dialogStyle": "custom"` (eigene Meldungsfenster innerhalb der IDE wie *Änderungen speichern?*), `"window.openFoldersInNewWindow": "off"` (Projektwechsel im selben Fenster) sowie erweiterte `files.watcherExclude`-Regeln. Bestehende JSON-/JSONC-Dateien werden beim Start schlüsselweise gemergt, ohne eigene Einstellungen zu überschreiben.
- Beim Autostart wird `/workspace` nur beim allerersten Start (ohne vorhandene `storage.json`) übergeben, damit Antigravity IDE 2.x das zuletzt geöffnete Projekt sauber wiederherstellt und keine doppelten Fenster öffnet.
- `wrapped-antigravity` härtet zusätzlich GTK/D-Bus (`NO_AT_BRIDGE=1`, `GTK_A11Y=none`, `GTK_USE_PORTAL=0`, sowie `DBUS_SESSION_BUS_ADDRESS=disabled:` ohne erreichbaren Session-Bus), und Openbox platziert Dialogfenster zentriert im Vordergrund (`layer=above`, `focusNew=yes`). Im Rechtsklick-Menü steht außerdem eine **Fensterliste** bereit, um verdeckte Dialoge oder Fenster jederzeit nach vorn zu holen.
- Sämtliche Startwege (eigene `.desktop`-Dateien unter `/usr/share/applications/` inkl. OAuth-URL-Handler für `antigravity-ide://` und `antigravity://` sowie Shims unter `/usr/local/bin/antigravity` und `/usr/local/bin/antigravity-ide`) laufen über `/usr/bin/wrapped-antigravity`, sodass immer dasselbe Profil und derselbe IPC-Socket genutzt werden.
- Die Bereinigung verwaister `SingletonLock`/`SingletonCookie`/`SingletonSocket`-Dateien erfolgt ausschließlich einmalig beim Container-Boot (`init-antigravity-setup`) sowie nach explizitem `--restart` / `--reset-workspace`, niemals bei regulären Folgeaufrufen.
- **Automatische Updates (`AUTO_UPDATE_IDE=true`):** Bei jedem Container-Start ruft `init-antigravity-update` `/usr/local/bin/antigravity-update` auf, prüft `https://antigravity.google/download/` und tauscht `/opt/antigravity-ide` bei einer neueren Linux-x64-IDE-2.x-Version atomar aus (leert nur `CachedData` und `Code Cache`; Settings, Extensions, Login und `/config/.local` bleiben unberührt). Bei Offline-/Download-Fehler startet die installierte Version normal weiter. Mit `AUTO_UPDATE_IDE=false` deaktivierbar.
- **Manuelle Prüfung / Update im laufenden Container:**
  ```bash
  docker exec antigravity-ide /usr/local/bin/antigravity-update --check-only
  docker exec antigravity-ide /usr/local/bin/antigravity-update --restart
  ```
- **Eigene Versions-Pins:** Beim lokalen Build lassen sich `--build-arg ANTIGRAVITY_VERSION=<ver>-<build-id>` oder `ANTIGRAVITY_DOWNLOAD_URL=<url>` übergeben (in GitHub Actions per `workflow_dispatch`-Inputs).
- **Rechtsklick auf den Desktop → „Antigravity neu starten“** sendet zuerst `SIGTERM` an den Main-Prozess (bis zu 20 s Zeit zum sauberen Schließen von `state.vscdb`), bereinigt verbleibende Prozesse sowie Lockfiles und startet die IDE neu.
- **Rechtsklick auf den Desktop → „Antigravity zurücksetzen (Workspace)“** (oder per Unraid-Konsole) setzt nur den zuletzt geöffneten Workspace-/Session-State zurück – Login, Extensions, `settings.json` und `mise`/`uv`-Runtimes bleiben vollständig erhalten:
  ```bash
  docker exec -d -u abc -e DISPLAY=:1 antigravity-ide /usr/bin/ide-reset-workspace
  ```
- Diagnoselogs:
  - Container-/Init-Logs: `docker logs antigravity-ide`
  - IDE-Startlog: `/config/.local/state/antigravity/launch.log`

---

## Eigenes Fork / GHCR-Build einrichten

Wenn du dieses Repository unter deinem eigenen GitHub-Account forkst:

1. Ersetze `n-martini/antigravity-ide-unraid` durch `<DEIN-USER>/<DEIN-REPO>` in:
   - [Dockerfile](../Dockerfile) (`org.opencontainers.image.source`)
   - [unraid/antigravity.xml](../unraid/antigravity.xml) (`<Repository>`, `<Support>`, `<Project>`)
   - [docker-compose.yml](../docker-compose.yml) (`image:`)
   - Download-URLs in [UNRAID_QUICK_SETUP.md](UNRAID_QUICK_SETUP.md) / [UNRAID_QUICK_SETUP.de.md](UNRAID_QUICK_SETUP.de.md)
2. Auf GitHub unter **Settings → Actions → General → Workflow permissions** → **Read and write permissions** aktivieren.
3. Push auf `main` – [build-and-push.yml](../.github/workflows/build-and-push.yml) prüft Skripte/Konfigurationen und veröffentlicht das Image auf GHCR. Geplante Läufe prüfen täglich um 04:00 UTC auf neue Antigravity-IDE-2.x-Versionen und bauen bei Bedarf automatisch neu (montags zusätzlich Baseimage-Rebuild).
4. Das fertige Package unter **Package settings** auf **Public** stellen.
