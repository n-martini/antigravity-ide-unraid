# Antigravity IDE – Self-Hosted für Unraid

🌐 [English](README.md) | **Deutsch**

Ein produktionsreifes Docker-Image, das die **Antigravity IDE 2.x** (offizielles Linux-x64-`.tar.gz` unter `/opt/antigravity-ide`) über **Selkies WebRTC** (Openbox) direkt im Browser bereitstellt – speziell optimiert für **Unraid** mit persistenten Entwickler-Runtimes und automatischen GHCR-Builds.

Das Image basiert auf `lscr.io/linuxserver/chrome:latest` (`--platform=linux/amd64`) und orientiert sich für das Chrome-Wrapping an [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity), verzichtet aber bewusst auf Certbot-Zwang (Port 80/443) und das eingestellte Legacy-1.x-APT-Repository.

---

## Features

- **Direkt im Browser nutzbar:** Openbox + Selkies WebRTC (`3001` HTTPS für direkten LAN-Zugriff inkl. Clipboard-API, `3000` HTTP für Reverse Proxies).
- **Optimiert für Unraid:** `PUID=99`, `PGID=100`, `--shm-size=2g`, kein rekursives `chown` über `/workspace`.
- **Persistente Runtimes (`mise` & `uv`):** Alle Sprachen, Virtual Environments, Extensions, Browserdaten und Caches liegen unter `/config` und überleben Container-Updates.
- **Deklaratives Setup:** Sprachen per `DEV_RUNTIMES="python@3.12,node@lts"`, zusätzliche Systempakete per `EXTRA_APT_PACKAGES` oder `/config/apt-packages.txt`.
- **Stabile Docker-Wrapper:** `--no-sandbox` + `"password-store": "basic"` für zuverlässige OAuth-Logins über Chrome, einheitlicher Startweg über den Wrapper, `files.simpleDialog.enable` + GTK-/D-Bus-Härtung gegen Ordnerdialog-Freezes, automatische `IDE_GPU=auto`-Erkennung (`--disable-gpu` ohne `/dev/dri/render*`), Session-Restore mit `/workspace` als Erststart-/Dialog-Default, Lockfile-Cleanup nur beim Boot und `/dev/shm`-Schutz.
- **Automatische Updates & Migration von v1.x auf v2.x:** Bei jedem Container-Start prüft `init-antigravity-update` automatisch auf neue Antigravity-IDE-2.x-Releases und aktualisiert `/opt/antigravity-ide` atomar (`AUTO_UPDATE_IDE=true`, bei Offline-/Download-Fehler startet die installierte Version normal weiter). Zusätzlich prüft GitHub Actions täglich um 04:00 UTC auf neue Releases und baut GHCR `:latest` automatisch neu (montags zusätzlich Baseimage-Rebuild). Der In-App-Updater bleibt deaktiviert (`"update.mode": "none"`). Beim Upgrade von alten v1.x-Containern werden veraltete Caches einmalig automatisch geleert (`.migrated-v2`), während `settings.json`, Extensions und `mise`/`uv`-Runtimes unter `/config/.local` erhalten bleiben.
- **Lokalisierung:** Unterstützt `TZ` (Default `Europe/Berlin`) und `KEYBOARD_LAYOUT` (z. B. `de`, `de:nodeadkeys`).
- **Automatische Updates:** Wöchentliche GitHub-Actions-Builds auf `ghcr.io/n-martini/antigravity-ide-unraid:latest`.

---

## Schnellstart

### Unraid (3 Schritte)

1. Template in der Unraid-Konsole herunterladen:
   ```bash
   mkdir -p /boot/config/plugins/dockerMan/templates-user
   curl -fsSL "https://raw.githubusercontent.com/n-martini/antigravity-ide-unraid/main/unraid/antigravity.xml" \
     -o /boot/config/plugins/dockerMan/templates-user/my-antigravity-ide.xml
   ```
2. **Docker → Add Container** öffnen, das Template **`antigravity-ide`** auswählen, Pfade/Zugangsdaten prüfen und **Apply** klicken.
3. **`https://<UNRAID-IP>:3001/`** im Browser öffnen.

👉 Ausführliche Anleitung: **[Unraid Quick Setup (Deutsch)](docs/UNRAID_QUICK_SETUP.de.md)** ([English](docs/UNRAID_QUICK_SETUP.md))

### Docker Compose

```bash
docker compose up -d
```

Alle Optionen (inkl. auskommentierter Blöcke für `/dev/dri`, NVIDIA GPU und `/var/run/docker.sock`) stehen in [docker-compose.yml](docker-compose.yml).

---

## Dokumentation

| Leitfaden | Deutsch | English |
| --- | --- | --- |
| **Unraid Schnellstart** | [docs/UNRAID_QUICK_SETUP.de.md](docs/UNRAID_QUICK_SETUP.de.md) | [docs/UNRAID_QUICK_SETUP.md](docs/UNRAID_QUICK_SETUP.md) |
| **Architektur, Reverse Proxy, Runtimes & Troubleshooting** | [docs/ADVANCED.de.md](docs/ADVANCED.de.md) | [docs/ADVANCED.md](docs/ADVANCED.md) |

---

## Lizenz

MIT — orientiert am Referenz-Projekt [`runzhliu/docker-antigravity`](https://github.com/runzhliu/docker-antigravity).
