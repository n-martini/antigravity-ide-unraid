# shellcheck shell=sh
# Persistente Entwickler-Umgebung für Antigravity IDE (alle Tool-Pfade unter /config)
# POSIX-/sh-kompatibel und sicher unter `set -u`.

if [ -n "${_AG_DEV_ENV_LOADED:-}" ]; then
  return 0 2>/dev/null || exit 0
fi
_AG_DEV_ENV_LOADED=1

export MISE_DATA_DIR="${MISE_DATA_DIR:-/config/.local/share/mise}"
export MISE_CONFIG_DIR="${MISE_CONFIG_DIR:-/config/.config/mise}"
export MISE_CACHE_DIR="${MISE_CACHE_DIR:-/config/.cache/mise}"
export MISE_NOT_FOUND_AUTO_INSTALL="${MISE_NOT_FOUND_AUTO_INSTALL:-false}"

export UV_CACHE_DIR="${UV_CACHE_DIR:-/config/.cache/uv}"
export UV_PYTHON_INSTALL_DIR="${UV_PYTHON_INSTALL_DIR:-/config/.local/share/uv/python}"
export UV_TOOL_DIR="${UV_TOOL_DIR:-/config/.local/share/uv/tools}"

export PIP_CACHE_DIR="${PIP_CACHE_DIR:-/config/.cache/pip}"
export NPM_CONFIG_CACHE="${NPM_CONFIG_CACHE:-/config/.cache/npm}"

export GOPATH="${GOPATH:-/config/.local/share/go}"
export CARGO_HOME="${CARGO_HOME:-/config/.local/share/cargo}"
export RUSTUP_HOME="${RUSTUP_HOME:-/config/.local/share/rustup}"

# PATH idempotent (ohne Duplikate) erweitern
_ag_prepend_path() {
  case ":${PATH:-}:" in
    *:"$1":*) ;;
    *) PATH="$1${PATH:+:${PATH}}" ;;
  esac
}

_ag_prepend_path "${CARGO_HOME}/bin"
_ag_prepend_path "${GOPATH}/bin"
_ag_prepend_path "${HOME:-/config}/.local/bin"
_ag_prepend_path "${MISE_DATA_DIR}/shims"
export PATH
unset -f _ag_prepend_path

# Interaktive Bash-Shells aktivieren mise dynamisch (nicht während VS Code Env-Auflösung)
# shellcheck disable=SC3028
if [ -n "${BASH_VERSION:-}" ] && [ -z "${VSCODE_RESOLVING_ENVIRONMENT:-}" ] && [ -z "${__MISE_ACTIVATE:-}" ]; then
  case "$-" in
    *i*)
      if command -v mise >/dev/null 2>&1; then
        __MISE_ACTIVATE=1
        eval "$(mise activate bash)"
      fi
      ;;
  esac
fi
