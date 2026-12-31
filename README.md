# MacShell — WacOS-Inspired macOS Shell for Omarchy

A unified, theme-isolated macOS Tahoe / Sequoia Liquid Glass shell experience for **Omarchy** (Arch Linux + Hyprland + Quickshell). All customizations live in user-owned locations (`~/.config/omarchy/` and `~/.local/bin/`) and activate cleanly only when the `Macshell` theme is selected.

Inspired by [WacOS](https://github.com/smartworldarafath/WacOS) (Windows 11 native Rust macOS shell), redesigned natively for Wayland/Hyprland/Quickshell.

## Repository Structure

```text
.
├── install.sh                 # Installer (--with-apps, --with-genie, --all)
├── theme/macshell/            # colors.toml, shell.toml, backgrounds/, icons/
├── shell-plugins/             # Quickshell plugins for omarchy-shell
│   ├── gopi.wacos-bar/        # Liquid-glass split menu bar + workspaces + global menus
│   ├── gopi.wacos-dock/       # Dock with magnification, auto-hide, stacks, Trash, Genie
│   ├── gopi.wacos-control-center/  # Wi-Fi, BT, DND, Animations, Display, Sound, MPRIS
│   ├── gopi.wacos-spotlight/  # App search, quick actions, = calculator, fd file search
│   ├── gopi.wacos-launchpad/  # Paginated 5x3 app launcher grid
│   ├── gopi.wacos-widgets/    # Desktop Clock, Calendar, Quick Launch, Pulse, Notes
│   ├── gopi.wacos-overlays/   # Mission Control, Spaces, App Switcher, Power, Notifications
│   └── gopi.wacos-hotcorners/ # Screen corner triggers
├── hooks/50-wacos-shell       # Theme-set & post-boot hook (activates/restores cleanly)
├── bin/wacos-genie            # Socket CLI for the native Hyprland Genie plugin
├── plugins/wacos-genie/       # C++23 / GLES3 Hyprland Genie shader plugin (WIP)
├── apps/                      # Standalone C++ / Qt Quick companion apps
│   ├── calendar/
│   ├── force-quit/
│   ├── photo-booth/
│   ├── settings/
│   └── time-machine/
├── GUIDE.md                   # Windows-shell → Omarchy conversion blueprint
└── WacOS-APPS.md              # Mapping of all 29 WacOS apps to Omarchy equivalents
```

## Quick Install

```bash
git clone https://github.com/Jarvis-os-tech/omarchy-macshell.git
cd omarchy-macshell
chmod +x install.sh
./install.sh              # theme, shell plugins, hooks, and CLI helper
./install.sh --all        # also builds wacos-genie plugin and Qt Quick apps
omarchy theme set "Macshell"
omarchy restart shell
```

Switching to any other Omarchy theme restores your previous `shell.json` layout and removes the `Macshell` Hyprland glass override automatically.

## Known Status / Caveats

- **Native Genie plugin (`plugins/wacos-genie/`):** Experimental C++23 / OpenGL ES 3.0 `IWindowTransformer` plugin built against Hyprland `0.57.2`. Mid-frame texture sampling is still under debugging; Hyprland C++ plugins must be rebuilt after major Hyprland upgrades.
- **Window titlebars:** `hyprbars` traffic lights (`#ff5f57` / `#febc2e` / `#28c840`) render on tiled and floating windows via `zz-macshell-glass.lua`. Standalone Electron apps that draw their own header (e.g., Antigravity) will show both bars unless excluded with `hyprbars:no_bar`.

## Requirements

- Omarchy (Arch Linux + Hyprland + Quickshell)
- Optional: `fd`, `grim`, `gio`, `brightnessctl`, `wpctl`, `nmcli`, `bluetoothctl`
- For building `apps/`: `cmake`, Qt 6 Quick, C++ compiler
- For building `plugins/wacos-genie/`: `g++`, `make`, `hyprland` headers, `libGLESv2`
