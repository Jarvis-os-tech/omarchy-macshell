#!/usr/bin/env bash
set -euo pipefail

OMARCHY_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
STATE_DIR="$HOME/.local/state/wacos-shell"
LOCAL_BIN="$HOME/.local/bin"
LOCAL_LIB="$HOME/.local/lib/wacos-genie"
GLASS_TOGGLE="$HOME/.local/state/omarchy/toggles/hypr/zz-macshell-glass.lua"

echo "Removing MacShell Hyprland override..."
rm -f "$STATE_DIR/standalone" "$GLASS_TOGGLE"

if [[ -x "$OMARCHY_CFG/hooks/theme-set.d/50-wacos-shell" ]]; then
  # Temporarily switch theme state if currently on macshell so the hook restores shell.json cleanly.
  theme_file="$HOME/.local/state/omarchy/current/theme.name"
  if [[ -r "$theme_file" ]]; then
    cur="$(<"$theme_file")"
    if [[ "$cur" == "macshell" || "$cur" == "macshell-light" ]]; then
      echo "Switching back to Tokyo Night before restoring shell..."
      omarchy theme set "Tokyo Night" >/dev/null 2>&1 || true
    fi
  fi
  "$OMARCHY_CFG/hooks/theme-set.d/50-wacos-shell" >/dev/null 2>&1 || true
fi

echo "Removing hooks, plugins, CLI helper, and theme..."
rm -f "$OMARCHY_CFG/hooks/theme-set.d/50-wacos-shell" "$OMARCHY_CFG/hooks/post-boot.d/50-wacos-shell"
rm -rf "$OMARCHY_CFG"/plugins/macshell.wacos-* "$OMARCHY_CFG"/plugins/gopi.wacos-*
rm -rf "$OMARCHY_CFG/themes/macshell"
rm -f "$LOCAL_BIN/wacos-genie"
rm -rf "$LOCAL_LIB"
rm -rf "$STATE_DIR"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi
if command -v omarchy >/dev/null 2>&1; then
  omarchy restart shell >/dev/null 2>&1 || true
fi

echo "MacShell removed and stock Omarchy shell restored."
