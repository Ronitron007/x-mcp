#!/bin/bash
# Wrapper that resolves node + xurl paths regardless of how the parent shell
# was launched. Cowork's local MCP bridge spawns processes from a non-interactive
# shell that doesn't source ~/.zshrc, so PATH lookups for nvm-installed tools fail.
# This script adds the common install locations explicitly.

set -e

# nvm — pick highest installed version (sorted)
if [ -d "$HOME/.nvm/versions/node" ]; then
  NVM_LATEST=$(ls -1 "$HOME/.nvm/versions/node" 2>/dev/null | sort -V | tail -1)
  if [ -n "$NVM_LATEST" ]; then
    export PATH="$HOME/.nvm/versions/node/$NVM_LATEST/bin:$PATH"
  fi
fi

# Homebrew (Apple Silicon, then Intel)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Volta and asdf, if present
[ -d "$HOME/.volta/bin" ] && export PATH="$HOME/.volta/bin:$PATH"
[ -d "$HOME/.asdf/shims" ] && export PATH="$HOME/.asdf/shims:$PATH"

# Resolve xurl for the MCP server. Prefer existing env var (lets users override).
if [ -z "${XURL_PATH:-}" ] || [ ! -x "${XURL_PATH:-}" ]; then
  if XURL_FOUND="$(command -v xurl 2>/dev/null)"; then
    export XURL_PATH="$XURL_FOUND"
  fi
fi

# Resolve node and exec the MCP server.
NODE_BIN="$(command -v node 2>/dev/null)"
if [ -z "$NODE_BIN" ]; then
  echo "ERROR: node not found. Install via nvm/brew/volta and re-launch." >&2
  exit 1
fi

exec "$NODE_BIN" "$@"
