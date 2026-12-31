#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OMARCHY_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
STATE_DIR="$HOME/.local/state/wacos-shell"
LOCAL_BIN="$HOME/.local/bin"
LOCAL_LIB="$HOME/.local/lib/wacos-genie"

BUILD_APPS=0
BUILD_GENIE=0
THEME_ONLY=0
APPLY_THEME=1

for arg in "$@"; do
  case "$arg" in
    --with-apps) BUILD_APPS=1 ;;
    --with-genie) BUILD_GENIE=1 ;;
    --all) BUILD_APPS=1; BUILD_GENIE=1 ;;
    --theme-only) THEME_ONLY=1 ;;
    --no-theme) APPLY_THEME=0 ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Installs MacShell as a complete desktop shell for Omarchy (Hyprland + Quickshell).

Options:
  --with-apps    Build and install the 5 standalone Qt Quick companion apps
  --with-genie   Build and install the native C++/GLES3 Hyprland Genie plugin
  --all          Same as --with-apps --with-genie
  --theme-only   Only activate MacShell while the Macshell theme is selected
  --no-theme     Keep your current Omarchy color theme (still enables full shell)
  -h, --help     Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ ! -d "$OMARCHY_CFG" ]]; then
  echo "Error: Omarchy config directory not found at $OMARCHY_CFG" >&2
  exit 1
fi

echo "Checking optional system tools..."
missing=()
for cmd in omarchy omarchy-shell hyprctl python3 fd grim gio brightnessctl wpctl nmcli bluetoothctl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    missing+=("$cmd")
  fi
done
if (( ${#missing[@]} > 0 )); then
  echo "  Note: missing tools (some widgets/features may be unavailable): ${missing[*]}"
else
  echo "  All recommended tools found."
fi

mkdir -p "$OMARCHY_CFG/themes" "$OMARCHY_CFG/plugins" \
  "$OMARCHY_CFG/hooks/theme-set.d" "$OMARCHY_CFG/hooks/post-boot.d" \
  "$STATE_DIR" "$LOCAL_BIN"

echo "Installing MacShell theme..."
rm -rf "$OMARCHY_CFG/themes/macshell"
cp -a "$REPO_DIR/theme/macshell" "$OMARCHY_CFG/themes/macshell"

echo "Installing Omarchy shell plugins..."
rm -rf "$OMARCHY_CFG"/plugins/gopi.wacos-*
for plugin_dir in "$REPO_DIR"/shell-plugins/macshell.wacos-*; do
  name="$(basename "$plugin_dir")"
  rm -rf "$OMARCHY_CFG/plugins/$name"
  cp -a "$plugin_dir" "$OMARCHY_CFG/plugins/$name"
done

echo "Installing theme-set and post-boot hooks..."
install -m 0755 "$REPO_DIR/hooks/50-wacos-shell" "$OMARCHY_CFG/hooks/theme-set.d/50-wacos-shell"
install -m 0755 "$REPO_DIR/hooks/50-wacos-shell" "$OMARCHY_CFG/hooks/post-boot.d/50-wacos-shell"

echo "Installing wacos-genie CLI helper..."
install -m 0755 "$REPO_DIR/bin/wacos-genie" "$LOCAL_BIN/wacos-genie"

if [[ $BUILD_GENIE -eq 1 ]]; then
  echo "Building and installing native Hyprland Genie plugin..."
  make -C "$REPO_DIR/plugins/wacos-genie"
  mkdir -p "$LOCAL_LIB"
  install -m 0755 "$REPO_DIR/plugins/wacos-genie/wacos-genie.so" "$LOCAL_LIB/wacos-genie.so"
fi

if [[ $BUILD_APPS -eq 1 ]]; then
  echo "Building and installing standalone Qt Quick apps..."
  for app_dir in "$REPO_DIR"/apps/*; do
    [[ -f "$app_dir/CMakeLists.txt" ]] || continue
    echo "  -> $(basename "$app_dir")"
    cmake -S "$app_dir" -B "$app_dir/build" -DCMAKE_BUILD_TYPE=Release
    cmake --build "$app_dir/build" -j"$(nproc)"
    cmake --install "$app_dir/build" --prefix "$HOME/.local"
  done
fi

if [[ $THEME_ONLY -eq 1 ]]; then
  rm -f "$STATE_DIR/standalone"
  echo "Mode: theme-only (MacShell activates when theme is set to 'Macshell')."
else
  touch "$STATE_DIR/standalone"
  echo "Mode: standalone shell (MacShell stays active across all Omarchy themes)."
fi

if [[ $APPLY_THEME -eq 1 ]] && command -v omarchy >/dev/null 2>&1; then
  echo "Applying Macshell theme..."
  omarchy theme set "Macshell" || echo "  Warning: could not set Macshell theme automatically."
fi

echo "Applying shell layout, Hyprland glass config, and restarting omarchy-shell..."
"$OMARCHY_CFG/hooks/theme-set.d/50-wacos-shell"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi
if command -v omarchy >/dev/null 2>&1; then
  omarchy restart shell >/dev/null 2>&1 || true
fi

echo ""
echo "MacShell setup complete!"
echo "  Revert anytime with: ./uninstall.sh"
