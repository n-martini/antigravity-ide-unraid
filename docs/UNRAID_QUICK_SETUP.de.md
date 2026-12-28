# Unraid Schnellstart-Anleitung

🌐 [English](UNRAID_QUICK_SETUP.md) | **Deutsch** · [← Zurück zur README](../README.de.md)

Mit dieser Anleitung läuft immer die **aktuelle offizielle Antigravity IDE 2.x** in wenigen Minuten auf deinem Unraid-Server – automatisch aktuell gehalten.

> **Voraussetzung:** Das GHCR-Package `ghcr.io/n-martini/antigravity-ide-unraid` muss auf GitHub auf **Public** stehen (oder es müssen GHCR-Zugangsdaten auf Unraid hinterlegt sein).

---

## Schritt 1: Unraid-Template einbinden

Öffne das **Unraid-Webterminal** und lade das Template in den Benutzer-Template-Ordner:

```bash
mkdir -p /boot/config/plugins/dockerMan/templates-user
curl -fsSL "https://raw.githubusercontent.com/n-martini/antigravity-ide-unraid/main/unraid/antigravity.xml" \
  -o /boot/config/plugins/dockerMan/templates-user/my-antigravity-ide.xml
```

*Alternative per SMB:* Lade [`unraid/antigravity.xml`](../unraid/antigravity.xml) herunter und kopiere die Datei nach:
`\\TOWER\flash\config\plugins\dockerMan\templates-user\my-antigravity-ide.xml`

---

## Schritt 2: Container anlegen

1. Öffne **Docker → Add Container**.
2. Wähle im Dropdown **Template** den Eintrag **`antigravity-ide`**.
3. Prüfe die wichtigsten Felder:

| Feld | Standardwert | Hinweis |
| --- | --- | --- |
| **Repository** | `ghcr.io/n-martini/antigravity-ide-unraid:latest` | Vorgebautes **Antigravity-IDE-2.x**-Image (tägliche Versionsprüfung + wöchentlicher Baseimage-Rebuild) |
| **Extra Parameters** | `--shm-size=2g` | Wichtig für stabiles Electron/Chromium-Rendering |
| **WebUI Port (HTTPS)** | `3001` | Direkter LAN-Zugriff (inkl. Browser-Clipboard-API) |
| **WebUI Port (HTTP)** | `3000` | Upstream-Port für Reverse Proxies |
| **Appdata (`/config`)** | `/mnt/user/appdata/antigravity` | Persistente IDE-Daten, Extensions, Runtimes & Caches *(Exclusive Share / Cache-Pool empfohlen)* |
| **Workspace (`/workspace`)** | `/mnt/user/projects` | Erststart- & Default-Dialogpfad; danach wird die letzte Session wiederhergestellt |
| **AUTO_UPDATE_IDE** | `true` | Prüft bei jedem Start auf `antigravity.google` & aktualisiert atomar auf die neueste IDE-2.x-Version |
| **PUID / PGID** | `99` / `100` | Unraid-Standard `nobody:users` |
| **DEV_RUNTIMES** | `python@3.12,node@lts` | Wird automatisch per `mise` nach `/config` installiert |
| **KEYBOARD_LAYOUT** | `de` | Bei Bedarf anpassen (z. B. `us`, `de:nodeadkeys`) |
| **CUSTOM_USER / PASSWORD** | *(leer)* | Für direkten Zugriff ohne vorgeschaltete Auth dringend setzen |

4. Klicke auf **Apply**.

---

## Schritt 3: IDE öffnen

- Der **erste Start** dauert je nach `DEV_RUNTIMES` etwa **1–3 Minuten**; danach werden bereits installierte Runtimes übersprungen und jeder Neustart prüft automatisch auf neuere Antigravity-IDE-2.x-Releases (~1 s, wenn bereits aktuell).
- Klicke auf das Container-Icon und wähle **WebUI** oder öffne **`https://<UNRAID-IP>:3001/`**.
- Beim ersten Aufruf zeigt der Browser eine Warnung wegen des selbstsignierten Zertifikats – klicke auf **Erweitert → Weiter zu ...**. Über HTTPS (`3001`) funktioniert die **Clipboard-API** im Browser zuverlässig.

---

## Nächste Schritte

Du suchst Reverse-Proxy-Konfiguration, eigene Runtimes (`mise` / `uv` / APT), GPU-Passthrough (`/dev/dri`), Architektur-Details oder Troubleshooting?

👉 Weiter zur **[Erweiterten Dokumentation (Deutsch)](ADVANCED.de.md)** ([English](ADVANCED.md))
