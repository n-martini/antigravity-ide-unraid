# syntax=docker/dockerfile:1

# Stage 1: Offizielles uv-Binary (ultra-schneller Python-Paket- & Versionsmanager)
FROM --platform=linux/amd64 ghcr.io/astral-sh/uv:latest AS uv

# Stage 2: Haupt-Image auf Basis von LinuxServer Chrome (Openbox + Selkies WebRTC)
FROM --platform=linux/amd64 lscr.io/linuxserver/chrome:latest

LABEL org.opencontainers.image.title="Antigravity IDE (Unraid / Selkies WebRTC)" \
      org.opencontainers.image.description="Self-hosted Antigravity IDE 2.x im Browser via Selkies WebRTC mit persistenten mise/uv-Runtimes, optimiert für Unraid." \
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
    MISE_NOT_FOUND_AUTO_INSTALL="false" \
    AUTO_UPDATE_IDE="true" \
    IDE_GPU="auto" \
    NO_AT_BRIDGE="1" \
    GTK_A11Y="none" \
    GTK_USE_PORTAL="0" \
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

# ── 1. Basis-Dev-Tooling, Electron-Libs, mise & Locales ───────────────────────
RUN set -euo pipefail \
    && echo "**** Installiere Basis-Entwicklerpakete & Electron/IDE-Abhängigkeiten ****" \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        bash-completion \
        build-essential \
        ca-certificates \
        curl \
        desktop-file-utils \
        fd-find \
        fonts-jetbrains-mono \
        git \
        gnupg \
        jq \
        libffi-dev \
        libgbm1 \
        libgtk-3-0 \
        libnss3 \
        libsecret-1-0 \
        libssl-dev \
        libxkbfile1 \
        libxshmfence1 \
        locales \
        nano \
        openssh-client \
        pkg-config \
        python3 \
        ripgrep \
        sqlite3 \
        tmux \
        unzip \
        wget \
        x11-xkb-utils \
        xdg-utils \
        zip \
        zlib1g-dev \
    && if ! ldconfig -p | grep -q 'libasound\.so\.2'; then \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends libasound2t64 || \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends libasound2; \
       fi \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && echo "**** Prüfe docker-cli ****" \
    && if ! command -v docker >/dev/null 2>&1; then \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends docker-ce-cli || \
         DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends docker.io; \
       fi \
    && echo "**** Installiere mise systemweit nach /usr/local/bin ****" \
    && curl -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh \
    && chmod 0755 /usr/local/bin/mise \
    && echo "**** Generiere en_US.UTF-8 & de_DE.UTF-8 Locales ****" \
    && sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/; s/^# *\(de_DE.UTF-8 UTF-8\)/\1/' /etc/locale.gen \
    && locale-gen en_US.UTF-8 de_DE.UTF-8 \
    && echo "**** Bereinige APT-Cache ****" \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /var/tmp/* /tmp/*

# ── 2. Antigravity IDE 2.x (offizielles Linux-x64 .tar.gz) nach /opt installieren ─
# Nutzt denselben atomaren Updater wie der Container-Start (AUTO_UPDATE_IDE=true).
# Bewusst in einem eigenen Layer direkt nach den Build-Args, damit neue Releases
# (oder ANTIGRAVITY_CACHE_BUST) nur diesen Download-Step invalidieren.
COPY root/usr/local/bin/antigravity-update /usr/local/bin/antigravity-update
RUN chmod 0755 /usr/local/bin/antigravity-update

ARG ANTIGRAVITY_VERSION=""
ARG ANTIGRAVITY_DOWNLOAD_URL=""
ARG ANTIGRAVITY_CACHE_BUST=""

RUN /usr/local/bin/antigravity-update --build

# ── 3. Original-Chrome-Binary für Wrapper sichern ─────────────────────────────
# Der Wrapper in root/usr/bin/google-chrome-stable übernimmt danach alle Aufrufe
# (inkl. xdg-open bei OAuth-Flows) und erzwingt --no-sandbox.
RUN set -euo pipefail \
    && if [ -f /usr/bin/google-chrome-stable ] && [ ! -f /usr/bin/google-chrome-stable.real ]; then \
         mv /usr/bin/google-chrome-stable /usr/bin/google-chrome-stable.real; \
       fi

# ── 4. dev-env.sh auch in interaktiven Non-Login-Bash-Shells laden ────────────
RUN set -euo pipefail \
    && if ! grep -q '/etc/profile.d/dev-env.sh' /etc/bash.bashrc 2>/dev/null; then \
         printf '\n# Antigravity persistente Entwickler-Umgebung\nif [ -r /etc/profile.d/dev-env.sh ]; then\n  . /etc/profile.d/dev-env.sh\nfi\n' >> /etc/bash.bashrc; \
       fi

# ── 5. Wrapper, Desktop-Starter, Defaults, dev-env.sh & s6-overlay kopieren ───
COPY root/ /

# ── 6. Ausführbare Rechte setzen, Desktop-Datenbank aktualisieren & /workspace ─
RUN set -euo pipefail \
    && chmod 0755 \
        /usr/local/bin/antigravity \
        /usr/local/bin/antigravity-ide \
        /usr/local/bin/antigravity-update \
        /usr/local/lib/antigravity/config-helper.py \
        /usr/bin/google-chrome-stable \
        /usr/bin/wrapped-chrome \
        /usr/bin/wrapped-antigravity \
        /usr/bin/ide-reset-workspace \
        /usr/bin/apply-keyboard-layout \
        /defaults/autostart \
        /defaults/autostart_wayland \
        /etc/profile.d/dev-env.sh \
        /etc/s6-overlay/s6-rc.d/init-antigravity-update/run \
        /etc/s6-overlay/s6-rc.d/init-antigravity-setup/run \
        /etc/s6-overlay/s6-rc.d/init-antigravity-apt/run \
        /etc/s6-overlay/s6-rc.d/init-antigravity-runtimes/run \
    && chmod 0644 \
        /usr/share/applications/antigravity-ide.desktop \
        /usr/share/applications/antigravity-ide-url-handler.desktop \
    && update-desktop-database /usr/share/applications || true \
    && mkdir -p /workspace \
    && chown abc:abc /workspace

EXPOSE 3000 3001

VOLUME ["/config", "/workspace"]

HEALTHCHECK --interval=30s --timeout=10s --start-period=90s --retries=3 \
  CMD curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${CUSTOM_PORT:-3000}/" | grep -qE '^(200|301|302|401)$'
