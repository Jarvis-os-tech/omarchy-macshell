#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OMARCHY_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
LOCAL_BIN="$HOME/.local/bin"

BUILD_APPS=0
BUILD_GENIE=0

for arg in "$@"; do
  case "$arg" in
    --with-apps) BUILD_APPS=1 ;;
    --with-genie) BUILD_GENIE=1 ;;
    --all) BUILD_APPS=1; BUILD_GENIE=1 ;;
    -h|--help)
      echo "Usage: ./install.sh [--with-apps] [--with-genie] [--all]"
      echo "Installs the MacShell theme, shell plugins, theme-set hooks, and CLI helper."
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

mkdir -p "$OMARCHY_CFG/themes" "$OMARCHY_CFG/plugins" \
  "$OMARCHY_CFG/hooks/theme-set.d" "$OMARCHY_CFG/hooks/post-boot.d" \
  "$LOCAL_BIN"

echo "Installing MacShell theme..."
rm -rf "$OMARCHY_CFG/themes/macshell"
cp -a "$REPO_DIR/theme/macshell" "$OMARCHY_CFG/themes/macshell"

echo "Installing Omarchy shell plugins..."
for plugin_dir in "$REPO_DIR"/shell-plugins/gopi.wacos-*; do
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
  echo "Building native Hyprland Genie plugin..."
  make -C "$REPO_DIR/plugins/wacos-genie"
fi

if [[ $BUILD_APPS -eq 1 ]]; then
  echo "Building standalone Qt Quick apps..."
  for app_dir in "$REPO_DIR"/apps/*; do
    [[ -f "$app_dir/CMakeLists.txt" ]] || continue
    echo "  -> $(basename "$app_dir")"
    cmake -S "$app_dir" -B "$app_dir/build" -DCMAKE_BUILD_TYPE=Release
    cmake --build "$app_dir/build" -j"$(nproc)"
    cmake --install "$app_dir/build" --prefix "$HOME/.local"
  done
fi

echo "Done. Activate with:"
echo "  omarchy theme set \"Macshell\""
echo "  omarchy restart shell"
