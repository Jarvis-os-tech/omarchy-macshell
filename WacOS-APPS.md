# WacOS -> Omarchy Shell App Decoupling Map

Source inspected: `/home/gopi/Projects/omarchy-shell/WacOS/WacOS_2.0/rust-teste/apps/` (29 built-in Rust/Win32 apps).

Per `GUIDE.md`, heavy built-in apps must stay **outside** the `omarchy-shell` Quickshell process—either mapped to native Omarchy/Arch Linux equivalents or built as standalone C++ / Qt Quick desktop apps via `omarchy-make-app`.

---

## 1. Native Omarchy / Linux Equivalents (18 apps)

| WacOS App Dir | Crate (`Cargo.toml`) | Purpose | Omarchy / Linux Equivalent | Notes |
|---|---|---|---|---|
| `arquivador` | `wacos-arquivador` | Archive Utility (zip/extract) | `folio` + `tar` / `unzip` / `7z` | Handled by file manager & CLI archive tools |
| `calculadora` | `wacos-calculadora` | Calculator | `omacalc` (`/usr/bin/omacalc`) | Native Omarchy Qt Quick calculator |
| `captura` | `wacos-captura` | Screenshot & screen recording | `omasnap` + `omarchy-capture-screenshot` / `omarchy-capture-region` / `omarchy-capture-screenrecording` | Native Wayland/Hyprland capture |
| `clima` | `wacos-clima` | Weather | `omarchy.weather` bar widget / `omarchy-weather-status` | Built-in shell plugin |
| `contatos` | `wacos-contatos` | Contacts | `Google Contacts.desktop` | Installed Omarchy web app (or custom web app) |
| `finder` | `wacos-finder` | File manager | `folio` (`/usr/bin/folio`) | Omarchy's native keyboard-first file manager |
| `fotos` | `wacos-fotos` | Photo viewer / library | `omaview` (`/usr/bin/omaview`) + `Google Photos.desktop` | Native picture viewer + optional web app |
| `lembretes` | `wacos-lembretes` | Reminders | `omarchy.reminders` | Built-in `omarchy-shell` overlay plugin |
| `mapas` | `wacos-mapas` | Maps (Apple Maps WebView2) | `Google Maps.desktop` / `Amap.desktop` | Or `omarchy-webapp-install` for `maps.apple.com` |
| `monitor` | `wacos-monitor` | Activity Monitor | `btop` (`Activity Monitor.desktop`) + `omarchy.monitor` | Native TUI monitor + bar widget |
| `musica` | `wacos-musica` | Music player | `omarchy.media` + `mpv` / `Spotify.desktop` | Built-in MPRIS media service + player |
| `notas` | `wacos-notas` | Notes | `omawrite` (`/usr/bin/omawrite`) | Native Qt Quick Markdown writing app |
| `preview` | `wacos-preview` | Image & PDF viewer/annotator | `omaview` (images) + `signed` (PDF fill/sign) + `chromium` (PDF view) | Native Omarchy apps |
| `quicktime` | `wacos-quicktime` | Media player & video trimmer | `mpv` / `omaview` + `omacut` (`/usr/bin/omacut`) | Playback + native Qt Quick video trimmer |
| `relogio` | `wacos-relogio` | Clock & world clock | `omarchy.clock` + `omarchy.elsewhen` | Built-in shell bar widgets |
| `safari` | `wacos-safari` | Web browser (WebView2) | `chromium` (`omarchy-browser.desktop`) | Omarchy default browser |
| `terminal` | `wacos-terminal` | Terminal emulator | `foot` (`omarchy-terminal.desktop` / `foot.desktop`) | Omarchy default terminal |
| `textedit` | `wacos-textedit` | Plain/rich text editor | `omawrite` + `nvim` (`omarchy-launch-editor.desktop`) | Markdown GUI or system editor |

---

## 2. Do Not Port — Windows / WacOS-2.0 Specific Plumbing (6 apps)

| WacOS App Dir | Crate (`Cargo.toml`) | Purpose | Why Not Ported / Omarchy Replacement |
|---|---|---|---|
| `appstore` | `wacos-appstore` | Microsoft Store / `winget` UI | Windows-only; replaced by `pacman` / `yay` & `omarchy-menu` |
| `cantos` | `wacos-cantos` | DWM window corner radius helper | Windows DWM-only; replaced by Hyprland `rounding` in `~/.config/hypr/looknfeel.lua` |
| `kit-galeria` | `wacos-kit-galeria` | `comum::kit` UI gallery | WacOS Rust UI testbed; replaced by `omarchy-dev-ui-preview` / `dev-gallery` |
| `setup` | `wacos-setup` | Windows WacOS installer | Windows-only; replaced by Omarchy themes, hooks, and dotfiles |
| `titulos` | `wacos-titulos` | macOS titlebars for Win32 windows | Windows-only; replaced by `omarchy-hyprland-titlebars` |
| `troca` | `wacos-troca` | C++ <-> Rust WacOS edition switcher | Legacy WacOS migration tool; obsolete on Omarchy |

---

## 3. Candidates for Custom `omarchy-make-app` Qt Quick Apps (5 apps)

These WacOS apps have no direct standalone GUI equivalent currently installed in Omarchy and should be built as standalone C++ / Qt Quick apps using `omarchy-make-app` if full feature parity is desired:

| WacOS App Dir | Crate (`Cargo.toml`) | Purpose | Proposed `omarchy-make-app` Target |
|---|---|---|---|
| `ajustes` | `wacos-ajustes` | System Settings | Qt Quick System Settings app wrapping `omarchy` theme, display, audio, Bluetooth, and power controls (supplements `omarchy-menu`) |
| `calendario` | `wacos-calendario` | Calendar | Standalone Qt Quick Calendar app (month/week/day views + `.ics` / local events) |
| `forcar` | `wacos-forcar` | Force Quit Applications | Lightweight Qt Quick dialog listing `hyprctl clients -j` windows with force-kill (`SIGKILL` / `hyprctl kill`) |
| `photobooth` | `wacos-photobooth` | Photo Booth (camera capture) | Qt Quick + `QtMultimedia` / PipeWire camera capture app for snapshots & clips |
| `timemachine` | `wacos-timemachine` | Time Machine backups | Qt Quick snapshot browser wrapping `omarchy-snapshot` / Btrfs snapshots |
