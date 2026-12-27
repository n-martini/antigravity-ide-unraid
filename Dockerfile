# syntax=docker/dockerfile:1

# Stage 1: Offizielles uv-Binary (ultra-schneller Python-Paket- & Versionsmanager)
FROM --platform=linux/amd64 ghcr.io/astral-sh/uv:latest AS uv

# Stage 2: Haupt-Image auf Basis von LinuxServer Chrome (Openbox + Selkies WebRTC)
FROM --platform=linux/amd64 lscr.io/linuxserver/chrome:latest

LABEL org.opencontainers.image.title="Antigravity IDE (Unraid / Selkies WebRTC)" \
      org.opencontainers.image.description="Self-hosted Antigravity IDE im Browser via Selkies WebRTC mit persistenten mise/uv-Runtimes, optimiert für Unraid." \
      org.opencontainers.image.source="https://github.com/n-martini/antigravity-ide-unraid" \
      org.opencontainers.image.licenses="MIT"

# ── Standard- & Persistenz-Umgebungsvariablen ─────────────────────────────────
# PIXELFLUX_WAYLAND=false erzwingt den stabilen Openbox + Xvfb + Selkies Stack
# (inkl. Openbox-Rechtsklickmenü, setxkbmap und zuverlässiger Electron-Darstellung).
# START_DOCKER=false verhindert, dass der optionale DinD-Daemon im Baseimage startet;
# die docker-cli funktioniert trotzdem direkt mit gemountetem /var/run/docker.sock.
ENV TITLE="Antigravity IDE" \
    TZ="Europe/Berlin" \
    PIXELFLUX_WAYLAND="false" \
    START_DOCKER="false" \
    WORKSPACE_DIR="/workspace" \
    DEV_RUNTIMES="python@3.12,node@lts" \
    EXTRA_APT_PACKAGES="" \
    KEYBOARD_LAYOUT="" \
    MISE_DATA_DIR="/config/.local/share/mise" \
    MISE_CONFIG_DIR="/config/.config/mise" \
    MISE_CACHE_DIR="/config/.cache/mise" \
    UV_CACHE_DIR="/config/.cache/uv" \
    UV_PYTHON_INSTALL_DIR="/config/.local/share/uv/python" \
    UV_TOOL_DIR="/config/.local/share/uv/tools" \
    PIP_CACHE_DIR="/config/.cache/pip" \
    NPM_CONFIG_CACHE="/config/.cache/npm" \
    GOPATH="/config/.local/share/go" \
    CARGO_HOME="/config/.local/share/cargo" \
    RUSTUP_HOME="/config/.local/share/rustup" \
    PATH="/config/.local/share/mise/shims:/config/.local/bin:/config/.local/share/go/bin:/config/.local/share/cargo/bin:${PATH}"

# uv & uvx systemweit nach /usr/local/bin kopieren
COPY --from=uv /uv /uvx /usr/local/bin/

# ── 1. Basis-Dev-Tooling, Antigravity IDE, mise, Icon & Locales ───────────────
RUN set -euo pipefail \
    && echo "**** Installiere Basis-Entwicklerpakete ****" \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        bash-completion \
        build-essential \
        ca-certificates \
        curl \
        fd-find \
        fonts-jetbrains-mono \
        git \
        gnupg \
        jq \
        libffi-dev \
        libssl-dev \
        locales \
        nano \
        openssh-client \
        pkg-config \
        ripgrep \
        sqlite3 \
        tmux \
        unzip \
        wget \
        x11-xkb-utils \
        zip \
        zlib1g-dev \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && echo "**** Prüfe docker-cli ****" \
    && if ! command -v docker >/dev/null 2>&1; then \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends docker-ce-cli || \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends docker.io; \
       fi \
    && echo "**** Richte offizielles Antigravity APT-Repository ein ****" \
    && install -d -m 0755 /etc/apt/keyrings \
    && curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
         | gpg --dearmor -o /etc/apt/keyrings/antigravity-repo-key.gpg \
    && chmod 0644 /etc/apt/keyrings/antigravity-repo-key.gpg \
    && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/antigravity-repo-key.gpg] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main" \
         > /etc/apt/sources.list.d/antigravity.list \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends antigravity \
    && echo "**** Installiere mise systemweit nach /usr/local/bin ****" \
    && curl -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh \
    && chmod 0755 /usr/local/bin/mise \
    && echo "**** Konfiguriere Selkies Web-Icon ****" \
    && mkdir -p /usr/share/selkies/www \
    && ICON_SRC="" \
    && for candidate in \
         /usr/share/pixmaps/antigravity.png \
         /usr/share/icons/hicolor/256x256/apps/antigravity.png \
         /usr/share/icons/hicolor/128x128/apps/antigravity.png \
         /usr/share/antigravity/resources/app/resources/linux/code.png; do \
         if [ -f "${candidate}" ]; then ICON_SRC="${candidate}"; break; fi; \
       done \
    && if [ -z "${ICON_SRC}" ]; then \
         ICON_SRC="$(find /usr/share/antigravity /usr/share/pixmaps /usr/share/icons -iname '*antigravity*.png' 2>/dev/null | head -n 1 || true)"; \
       fi \
    && if [ -n "${ICON_SRC}" ]; then \
         cp -f "${ICON_SRC}" /usr/share/selkies/www/icon.png; \
         chmod 0644 /usr/share/selkies/www/icon.png; \
       else \
         echo "WARNUNG: Kein Antigravity-PNG gefunden, behalte Standard-Selkies-Icon."; \
       fi \
    && echo "**** Generiere en_US.UTF-8 & de_DE.UTF-8 Locales ****" \
    && sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/; s/^# *\(de_DE.UTF-8 UTF-8\)/\1/' /etc/locale.gen \
    && locale-gen en_US.UTF-8 de_DE.UTF-8 \
    && echo "**** Bereinige APT-Cache ****" \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /var/tmp/* /tmp/*

# ── 2. Original-Chrome-Binary für Wrapper sichern ─────────────────────────────
# Der Wrapper in root/usr/bin/google-chrome-stable übernimmt danach alle Aufrufe
# (inkl. xdg-open bei OAuth-Flows) und erzwingt --no-sandbox.
RUN set -euo pipefail \
    && if [ -f /usr/bin/google-chrome-stable ] && [ ! -f /usr/bin/google-chrome-stable.real ]; then \
         mv /usr/bin/google-chrome-stable /usr/bin/google-chrome-stable.real; \
       fi

# ── 3. dev-env.sh auch in interaktiven Non-Login-Bash-Shells laden ────────────
RUN set -euo pipefail \
    && if ! grep -q '/etc/profile.d/dev-env.sh' /etc/bash.bashrc 2>/dev/null; then \
         printf '\n# Antigravity persistente Entwickler-Umgebung\nif [ -r /etc/profile.d/dev-env.sh ]; then\n  . /etc/profile.d/dev-env.sh\nfi\n' >> /etc/bash.bashrc; \
       fi

# ── 4. Wrapper, Defaults, dev-env.sh & s6-overlay Init-Skripte kopieren ───────
COPY root/ /

# ── 5. Ausführbare Rechte setzen & /workspace anlegen ─────────────────────────
RUN set -euo pipefail \
    && chmod 0755 \
        /usr/bin/google-chrome-stable \
        /usr/bin/wrapped-chrome \
        /usr/bin/wrapped-antigravity \
        /usr/bin/ide-reset-workspace \
        /usr/bin/apply-keyboard-layout \
        /defaults/autostart \
        /defaults/autostart_wayland \
        /etc/profile.d/dev-env.sh \
        /etc/s6-overlay/s6-rc.d/init-antigravity-setup/run \
        /etc/s6-overlay/s6-rc.d/init-antigravity-apt/run \
        /etc/s6-overlay/s6-rc.d/init-antigravity-runtimes/run \
    && mkdir -p /workspace \
    && chown abc:abc /workspace

EXPOSE 3000 3001

VOLUME ["/config", "/workspace"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=90s --retries=3 \
  CMD curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${CUSTOM_PORT:-3000}/" | grep -qE '^(200|301|302|401)$'
