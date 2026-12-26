#!/usr/bin/env bash
set -euo pipefail

if [[ -f ~/Library/LaunchAgents/homebrew.mxcl.colima.plist ]] && command -v brew &>/dev/null; then
  brew services stop colima
fi
