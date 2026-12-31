# MacShell — WacOS-Inspired macOS Shell for Omarchy

A unified, theme-isolated macOS Tahoe / Sequoia Liquid Glass shell experience for **Omarchy** (Arch Linux + Hyprland + Quickshell). All customizations live in user-owned locations (`~/.config/omarchy/` and `~/.local/bin/`) and activate cleanly only when the `Macshell` theme is selected.

Inspired by [WacOS](https://github.com/smartworldarafath/WacOS) (Windows 11 native Rust macOS shell), redesigned natively for Wayland/Hyprland/Quickshell.

## Repository Structure

```text
.
├── install.sh                 # Installer (--with-apps, --with-genie, --all)
├── theme/macshell/            # colors.toml, shell.toml, backgrounds/, icons/
├── shell-plugins/             # Quickshell plugins for omarchy-shell
│   ├── macshell.wacos-bar/        # Liquid-glass split menu bar + workspaces + global menus
│   ├── macshell.wacos-dock/       # Dock with magnification, auto-hide, stacks, Trash, Genie
│   ├── macshell.wacos-control-center/  # Wi-Fi, BT, DND, Animations, Display, Sound, MPRIS
│   ├── macshell.wacos-spotlight/  # App search, quick actions, = calculator, fd file search
│   ├── macshell.wacos-launchpad/  # Paginated 5x3 app launcher grid
│   ├── macshell.wacos-widgets/    # Desktop Clock, Calendar, Quick Launch, Pulse, Notes
│   ├── macshell.wacos-overlays/   # Mission Control, Spaces, App Switcher, Power, Notifications
│   └── macshell.wacos-hotcorners/ # Screen corner triggers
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

`./install.sh` sets up **MacShell as a complete desktop shell** immediately — it installs the plugins, theme, Hyprland glass/blur/traffic-lights config, and hooks, marks standalone mode so the shell stays active across all Omarchy themes, applies `Macshell`, and restarts `omarchy-shell`:

```bash
git clone https://github.com/Jarvis-os-tech/omarchy-macshell.git
cd omarchy-macshell
chmod +x install.sh uninstall.sh
./install.sh              # full MacShell setup (bar, dock, widgets, overlays, glass, theme)
./install.sh --all        # also builds wacos-genie native plugin and 5 Qt Quick apps
```

Optional flags:
- `--no-theme` — keep your current Omarchy color theme while enabling the full MacShell layout
- `--theme-only` — activate MacShell only when the `Macshell` theme is selected
- `--with-apps` — build and install `calendar`, `force-quit`, `photo-booth`, `settings`, and `time-machine`
- `--with-genie` — build and install the experimental C++/GLES3 Hyprland Genie plugin to `~/.local/lib/wacos-genie/`

### Uninstall

```bash
./uninstall.sh
```

Removes standalone mode, restores your previous `shell.json` and Hyprland config, deletes the `macshell.wacos-*` plugins/hooks/theme, and restarts `omarchy-shell`.

## Known Status / Caveats

- **Native Genie plugin (`plugins/wacos-genie/`):** Experimental C++23 / OpenGL ES 3.0 `IWindowTransformer` plugin built against Hyprland `0.57.2`. Mid-frame texture sampling is still under debugging; Hyprland C++ plugins must be rebuilt after major Hyprland upgrades.
- **Window titlebars:** `hyprbars` traffic lights (`#ff5f57` / `#febc2e` / `#28c840`) render on tiled and floating windows via `zz-macshell-glass.lua`. Standalone Electron apps that draw their own header (e.g., Antigravity) will show both bars unless excluded with `hyprbars:no_bar`.

## Requirements

- Omarchy (Arch Linux + Hyprland + Quickshell)
- Optional: `fd`, `grim`, `gio`, `brightnessctl`, `wpctl`, `nmcli`, `bluetoothctl`
- For building `apps/`: `cmake`, Qt 6 Quick, C++ compiler
- For building `plugins/wacos-genie/`: `g++`, `make`, `hyprland` headers, `libGLESv2`
