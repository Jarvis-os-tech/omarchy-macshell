# MacShell — macOS Liquid Glass Shell for Omarchy

A complete macOS Tahoe / Sequoia Liquid Glass desktop shell for **Omarchy** (Arch Linux + Hyprland + Quickshell). All files live in user-owned locations (`~/.config/omarchy/`, `~/.local/bin/`, `~/.local/lib/`) so updates to Omarchy never wipe your setup.

Inspired by [WacOS](https://github.com/smartworldarafath/WacOS) (Windows 11 native Rust macOS shell), redesigned natively for Wayland, Hyprland, and Quickshell.

## Features

- **Theme-isolated by default** — activates only when the `Macshell` theme is selected, and cleanly restores your previous `shell.json`, bar, dock, and Hyprland config when you switch to any other theme.
- **Split Liquid Glass menu bar (`macshell.wacos-bar`)** — Omarchy OS menu, active app menus, workspace indicators, tray drawer, and status controls.
- **macOS-style Dock (`macshell.wacos-dock`)** — parabolic magnification wave, `first-app` / `hidden` / `always` auto-hide, Downloads & Documents stacks (grid/fan), Trash can, and Genie minimize/restore integration.
- **Control Center (`macshell.wacos-control-center`)** — Wi-Fi, Bluetooth, DND, Animations, Display brightness, Sound volume, and native MPRIS media controls.
- **Spotlight (`macshell.wacos-spotlight`)** — instant app search, quick actions, `=` calculator, and debounced `fd` file search.
- **Launchpad (`macshell.wacos-launchpad`)** — paginated 5×3 app grid with live filtering and keyboard paging.
- **Desktop Widgets (`macshell.wacos-widgets`)** — Clock, Calendar, Quick Launch, System Pulse (battery/memory), and persistent Quick Notes.
- **Overlays & Hot Corners** — Mission Control, Spaces, App Switcher, Notification Center, Power dialog, and corner triggers.
- **Compositor Glass & Traffic Lights** — Hyprland squircle rounding, frosted blur, drop shadows, smooth macOS curves, and left-aligned `#ff5f57` / `#febc2e` / `#28c840` `hyprbars` buttons.
- **5 Standalone Qt Quick Apps** — `calendar`, `force-quit`, `photo-booth`, `settings`, and `time-machine`.

## Quick Install

`./install.sh` installs **MacShell as a theme-isolated setup** — it checks recommended tools, installs the theme, all plugins, Hyprland glass/traffic-lights hooks, and CLI helper, switches to the `Macshell` theme, and restarts `omarchy-shell`. Switching to any other Omarchy theme cleanly restores your previous shell layout and Hyprland config.

```bash
git clone https://github.com/Jarvis-os-tech/omarchy-macshell.git
cd omarchy-macshell
chmod +x install.sh uninstall.sh
./install.sh              # install theme, plugins, hooks, and activate Macshell
./install.sh --all        # also builds wacos-genie native plugin and 5 Qt Quick apps
```

Optional flags:
- `--no-theme` — install everything without switching to `Macshell` right away
- `--with-apps` — build and install the 5 standalone Qt Quick companion apps
- `--with-genie` — build and install the experimental C++/GLES3 Hyprland Genie plugin to `~/.local/lib/wacos-genie/`

### Uninstall

```bash
./uninstall.sh
```

Restores your previous `shell.json` and Hyprland config, deletes the `macshell.wacos-*` (and any legacy `gopi.wacos-*`) plugins, hooks, theme, and CLI helper, and restarts `omarchy-shell`.

## Default Shortcuts (MacShell Active)

| Shortcut | Action |
| :--- | :--- |
| `ALT + SPACE` | Spotlight |
| `SUPER + F4` | Launchpad |
| `SUPER + ALT + C` | Control Center |
| `SUPER + F3` / 3-finger swipe up | Mission Control |
| `SUPER + SHIFT + F3` | Spaces |
| `ALT + ESCAPE` | App Switcher |
| `SUPER + ALT + N` | Notification Center |
| `SUPER + ALT + P` | Power Dialog |
| `SUPER + ALT + A` | Assistant |
| `SUPER + ALT + W` | Desktop Widgets Gallery |
| `CTRL + ALT + ESCAPE` | Force Quit (`wacos-force-quit` or `omarchy-taskbar`) |
| `SUPER + ALT + E` | System Settings (`wacos-settings` or `omarchy-menu`) |

## Repository Structure

```text
.
├── install.sh                 # Full shell installer (--with-apps, --with-genie, --all, --theme-only, --no-theme)
├── uninstall.sh               # Cleanly reverts to stock Omarchy
├── theme/macshell/            # colors.toml, shell.toml, backgrounds/, icons/
├── shell-plugins/             # Quickshell plugins for omarchy-shell (macshell.wacos-*)
│   ├── macshell.wacos-bar/
│   ├── macshell.wacos-dock/
│   ├── macshell.wacos-control-center/
│   ├── macshell.wacos-spotlight/
│   ├── macshell.wacos-launchpad/
│   ├── macshell.wacos-widgets/
│   ├── macshell.wacos-overlays/
│   └── macshell.wacos-hotcorners/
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

## Requirements

- **Core:** Omarchy (Arch Linux + Hyprland + Quickshell)
- **Recommended tools:** `fd`, `grim`, `gio`, `brightnessctl`, `wpctl`, `nmcli`, `bluetoothctl`, `python3`
- **Building `apps/`:** `cmake`, Qt 6 Quick, C++ compiler
- **Building `plugins/wacos-genie/`:** `g++`, `make`, `hyprland` headers, `libGLESv2`

## Known Status / Caveats

- **Native Genie plugin (`plugins/wacos-genie/`):** Experimental C++23 / OpenGL ES 3.0 `IWindowTransformer` plugin built against Hyprland `0.57.2`. Mid-frame texture sampling is still under debugging; Hyprland C++ plugins must be rebuilt after major Hyprland upgrades.
- **Window titlebars:** `hyprbars` traffic lights render on tiled and floating windows via `zz-macshell-glass.lua`. Standalone Electron apps that draw their own header (e.g., Antigravity) will show both bars unless excluded with `hyprbars:no_bar`.
