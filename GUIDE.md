# Guide: Building an Omarchy Theme & Converting a Windows Shell into the Omarchy Shell

This guide is a step-by-step blueprint for turning a Windows desktop shell (for example, macOS-style "liquid glass" shells like **GlassShell** or **WacOS** built with Win32/Direct2D/DirectComposition) into a native **Omarchy** setup (Arch Linux + Hyprland + Quickshell).

Follow it in order. Do not skip verification steps.

---

## 0. Core Rules & Safe Boundaries

- **Never edit `/usr/share/omarchy/`** (`bin/`, `config/`, `default/`, `shell/`, `themes/`, `migrations/`). Reading it as a reference is safe; edits are wiped on `omarchy update`.
- **Always work in user-owned locations:**
  - Custom theme: `~/.config/omarchy/themes/<slug>/`
  - Shell & bar config: `~/.config/omarchy/shell.json`
  - Shell plugins/widgets/panels: `~/.config/omarchy/plugins/<username>.<name>/`
  - Hyprland config: `~/.config/hypr/`
  - Automation hooks: `~/.config/omarchy/hooks/`
  - Launcher/menu extensions: `~/.config/omarchy/extensions/omarchy-menu.jsonc`
- **Do not replace `omarchy-shell` with a competing standalone `ShellRoot` daemon.** Build widgets, popups, and overlays as **Omarchy shell plugins** so they share Quickshell's theme, fonts, motion, IPC, and hot-reload lifecycle.
- **Keep idle cost at zero.** Idle widgets must start no timers or background polling processes.
- **Always back up** `~/.config/hypr/` files before editing them.

---

## 1. Windows Shell → Omarchy Architecture Mapping

Before writing code, inventory every feature of the source Windows shell and map it to the matching Omarchy primitive.

| Windows Shell Component (Win32 / D2D / DComp) | Omarchy Target | Notes / Location |
|---|---|---|
| **Theme / Design Tokens / Dark & Light Mode** | `colors.toml` | `~/.config/omarchy/themes/<slug>/colors.toml` — generates colors for terminals, Hyprland, btop, editors, shell, boot splash, login screen via `$OMARCHY_PATH/default/themed/*.tpl` |
| **Wallpapers / Dynamic Backgrounds** | `backgrounds/` | `1-<name>.jpg`, `2-<name>.jpg`, … (≥ 1920×1080) inside the theme directory |
| **Liquid Glass / Acrylic / DWM Blur** | Hyprland blur + glassy bar | `~/.config/hypr/looknfeel.lua` + `omarchy bar background glassy` + translucent QML surfaces driven by `Commons.Color` |
| **Top Bar / Global Menu / System Tray** | `omarchy bar` + `BarWidget` plugins | Layout in `~/.config/omarchy/shell.json` (`left`, `centerBegin`, `center`, `centerEnd`, `right`, `tray`); custom widgets in `~/.config/omarchy/plugins/` |
| **Control Center / Quick Flyouts** (Wi-Fi, BT, audio, brightness, media, calendar, weather) | `PopupCard` or `KeyboardPanel` plugin | Uses `qs.Ui` components and `omarchy-shell` IPC; pair with existing system utilities instead of reimplementing daemons |
| **Bottom Dock** (magnification, running indicators, pinned apps) | `omarchy dock` (or cloned/custom plugin) | `omarchy dock position`, `visibility` (`always\|first-app\|hidden\|off`), `pin`/`unpin` |
| **Spotlight / Quick Search** (`Alt+Space`) | `KeyboardPanel` plugin or menu extension | Bind in `~/.config/hypr/bindings.lua` (`o.bind` / `o.rebind`); reference `$OMARCHY_PATH/shell/plugins/panels/clock/` |
| **Launchpad** (paginated app grid) | `KeyboardPanel` overlay plugin | Read desktop entries; paginate and filter cleanly; close on `Esc` or click outside |
| **Desktop Widgets** (Clock, Calendar, Weather, Notes, Battery, Media) | Opt-in QML plugin surfaces | Keep 0% idle overhead; disclose any network access and allow disabling |
| **Window Switcher (`Alt+Tab`) & Snap Zones** | Hyprland native rules/binds + plugin | Do not fight the compositor; extend with Hyprland binds/rules or a lightweight plugin |
| **Spring Animations & Reduced Motion** | `Style.duration(ms)` + `Style.easeOut` | Returns `0` when `omarchy toggle animations` is off; keep under 300 ms |
| **Localization (i18n) & RTL** | `Commons.Translations` + `i18n/*.json` | Flat JSON catalogs, `%1` placeholders, CLDR plurals, `Commons.I18n.formatNumber()` |
| **Heavy Built-in Apps** (Settings, Notes, Calculator, etc.) | Optional standalone desktop apps | C++ / Qt Quick via `omarchy-make-app` — keep out of the shell plugin process |

### What **Not** to Port Literally
- Win32 taskbar hiding, AppBar registration, `explorer.exe` replacement
- Direct3D 11 / WARP swap chains and `DComposition` backdrops
- Win32 system tray hook mirrors or `SetWinEventHook` loops
- Windows-specific PowerTools hooks, registry edits, or WinHTTP updaters
- Continuous polling timers that wake the CPU/GPU when idle

---

## 2. Phase 1 — Build the Omarchy Theme

A theme is a directory `~/.config/omarchy/themes/<slug>/` (slug `liquid-glass` displays as **Liquid Glass**) containing:

```text
~/.config/omarchy/themes/<slug>/
├── colors.toml
└── backgrounds/
    ├── 1-<name>.jpg
    ├── 2-<name>.jpg
    └── 3-<name>.jpg
```

### Step 1.1: Create `colors.toml`
Copy a stock theme with the same `mode` (`dark` or `light`) from `/usr/share/omarchy/themes/`:

```bash
mkdir -p ~/.config/omarchy/themes/<slug>/backgrounds
cp /usr/share/omarchy/themes/<matching-stock-theme>/colors.toml ~/.config/omarchy/themes/<slug>/colors.toml
```

Keep **every required key** when adjusting hex values:
- `mode` (`dark` or `light`)
- `accent`, `selection`, `muted`
- `background`, `dark_background`, `darker_background`, `lighter_background`
- `foreground`, `dark_foreground`, `light_foreground`, `bright_foreground`
- `red`, `yellow`, `green`, `cyan`, `blue`, `magenta`, `orange`, `brown`
- `bright_red`, `bright_yellow`, `bright_green`, `bright_cyan`, `bright_blue`, `bright_magenta`

**Readability targets:**
- `foreground` on `background`: **≥ 7:1** contrast
- `accent` and ANSI colors on `background`: **≥ 3:1** contrast

**Do not** pre-generate `alacritty.toml`, `foot.ini`, `ghostty.conf`, `kitty.conf`, `neovim.lua`, `vscode.json`, or `hyprland.lua` unless you intentionally need to override Omarchy's templates. Leave them out so Omarchy generates everything consistently from `colors.toml`.

> Note: If a theme is later published and installed via `omarchy theme install <git-url>`, Omarchy automatically strips code-executing files (`*.lua`, terminal configs, `vscode.json`) and regenerates them from `colors.toml`. Non-code overrides (`btop.theme`, `chromium.theme`, `helix.toml`, `keyboard.rgb`, `shell.toml`) are kept.

### Step 1.2: Add Wallpapers (`backgrounds/`)
- Add **2 to 4** real photographs or artwork files named `1-<name>.jpg`, `2-<name>.jpg`, etc., each **≥ 1920×1080**.
- **Never** draw wallpapers procedurally with ImageMagick or code (they look blurry/muddy).
- Download candidates (for example from Wallhaven's public API with short 1–2 word queries), build a contact sheet, and inspect by eye before picking:

```bash
mkdir -p /tmp/candidates && cd /tmp/candidates
for q in dark+glass minimal+horizon; do
  curl -s "https://wallhaven.cc/api/v1/search?q=$q&categories=100&purity=100&atleast=1920x1080&ratios=landscape&sorting=relevance" \
    | jq -r '.data[:4][].path'
done | while read -r url; do curl -sLO "$url"; done

magick montage -font "$(fc-match -f '%{file}' sans)" -label '%f' /tmp/candidates/* \
  -resize 480x270^ -gravity center -extent 480x270 -geometry +4+4 -tile 4x \
  -depth 8 -quality 85 /tmp/candidates.jpg
```

Copy your chosen 2–4 images into `~/.config/omarchy/themes/<slug>/backgrounds/`.

### Step 1.3: Preview, Fix, and Apply
```bash
omarchy agent look theme ~/.config/omarchy/themes/<slug>
```
1. Open the rendered preview image path printed by the command.
2. Fix every reported key/contrast/size issue and any color that clashes with the first background.
3. Re-run `omarchy agent look theme` until clean.
4. Apply the theme:

```bash
omarchy theme set "<Theme Display Name>"
```

---

## 3. Phase 2 — Configure Base Shell, Dock & Hyprland

Match the Windows shell's broad layout and glass aesthetic using built-in controls before writing custom QML.

### Step 2.1: Bar & Dock Layout (`~/.config/omarchy/shell.json`)
```bash
omarchy bar position top
omarchy bar background glassy          # opaque | glassy | none | cycle
omarchy dock position bottom
omarchy dock visibility first-app      # always | first-app | hidden | off
omarchy dock pin folio
```
Bar sections in order: `left`, `centerBegin`, `center`, `centerEnd`, `right` (plus `tray` inside the tray drawer). Keep widgets beside the clock in `centerBegin` or `centerEnd`, not `center`, so the clock stays centered.

### Step 2.2: Hyprland Look & Feel (`~/.config/hypr/`)
Back up before editing:
```bash
cp ~/.config/hypr/looknfeel.lua ~/.config/hypr/looknfeel.lua.bak.$(date +%s)
cp ~/.config/hypr/bindings.lua ~/.config/hypr/bindings.lua.bak.$(date +%s)
```
Configure gaps, borders, corner rounding, blur, and opacity in `~/.config/hypr/looknfeel.lua` (see `/usr/share/omarchy/default/hypr/` for reference). Always validate after saving:
```bash
hyprctl reload && hyprctl configerrors
```
`hyprctl configerrors` must return empty output.

### Step 2.3: Fonts & Icons
```bash
omarchy font list
omarchy font set "<Nerd Font Name>"
omarchy icons list
omarchy icons set "<Icon Set Name>"
```

---

## 4. Phase 3 — Convert Shell Components into Omarchy Plugins

Each ported module (Control Center, Media/Island widget, Spotlight, Launchpad, Desktop Widgets) should be a self-contained plugin under `~/.config/omarchy/plugins/<username>.<name>/`.

To customize a **built-in** widget instead of writing from scratch, clone it first:
```bash
omarchy plugin clone omarchy.workspaces
# Edit ~/.config/omarchy/plugins/<username>.workspaces/
```

### Step 3.1: Plugin Structure & Manifest
```text
~/.config/omarchy/plugins/<username>.<name>/
├── manifest.json
├── BarWidget.qml
└── i18n/
    └── en.json
```

Minimal `manifest.json` for a bar widget:
```json
{
  "schemaVersion": 1,
  "id": "macshell.control-center",
  "name": "Control Center",
  "version": "1.0.0",
  "author": "omarchy-macshell",
  "description": "Quick toggles and system controls in a glass popup",
  "kinds": ["bar-widget"],
  "entryPoints": { "barWidget": "BarWidget.qml" },
  "barWidget": {
    "displayName": "Control Center",
    "description": "Quick toggles and system controls",
    "category": "System",
    "allowMultiple": false,
    "defaultSection": "right"
  }
}
```

### Step 3.2: Minimal `BarWidget.qml` + `PopupCard` Pattern
```qml
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "macshell.control-center"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  function close() { popupOpen = false }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰒓"
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(280))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: strings.t("title")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
    }
  }
}
```

For keyboard-driven overlays (Spotlight, Launchpad), inspect `$OMARCHY_PATH/shell/plugins/panels/clock/` as the canonical reference for `KeyboardPanel`, `shell.json` settings, and IPC handlers. Bind hotkeys in `~/.config/hypr/bindings.lua` using `o.bind` or `o.rebind` to invoke `omarchy-shell` IPC.

### Step 3.3: Non-Negotiable Plugin Rules

1. **Property name collisions:** Never declare custom properties named `state`, `visible`, `enabled`, `width`, or `opacity` — they collide with QML `Item` properties.
2. **Icons:** Use Nerd Font `md-` (Material Design) glyphs pasted directly into `text`. If using Unicode escapes past U+FFFF, always brace them (`"\u{F051F}"`, not `"\uF051F"`).
   ```bash
   curl -s https://raw.githubusercontent.com/ryanoasis/nerd-fonts/master/glyphnames.json \
     | jq -r 'to_entries[] | select(.key | test("^md-.*tune")) | "\(.key) \(.value.char)"'
   ```
3. **UI safety (plugins run unsandboxed inside `omarchy-shell`):**
   - Set `textFormat: Text.PlainText` on every `Text` element displaying dynamic/untrusted data (QML defaults to `AutoText`, which can parse markup).
   - Bound and validate external/network responses (timeouts, size limits, length limits).
   - Never execute downloaded content or interpolate untrusted strings into shell commands.
   - Disclose periodic network requests (e.g., weather) and make them toggleable.
4. **Motion:**
   - Reuse `PopupCard`, `KeyboardPanel`, and `Button` transitions first.
   - Always wrap durations in `Style.duration(ms)` (never bare numbers).
   - Use `Style.easeOut` (`Easing.Bezier`) or `Easing.OutCubic`. No ease-in, no bounce.
   - Keep animations under 300 ms (~180 ms in, ~120 ms out). Scale from `0.95–0.97` with `opacity: 0`, never from `0`.
   - Do not animate high-frequency keystroke panels.
5. **Localization & RTL:**
   - Store strings in `i18n/en.json` (and additional Omarchy locale codes as needed) as flat JSON.
   - Use whole sentences with `%1` placeholders and `.arg()` (never concatenate translated fragments).
   - Use `strings.tn(key, count)` with CLDR plural objects (`one`, `other`, …).
   - Format numbers with `Commons.I18n.formatNumber(value, decimals)` and dates with `Qt.locale(Commons.I18n.formatLocale)`.
   - Keep `strings.t(...)` inside bindings so live language switches re-render.
   - Mirror explicit `x` layouts under `LayoutMirroring.enabled`, swap directional glyphs using `Commons.I18n.rightToLeft`, and handle Left/Right keys via `Util.readingKey(event)`.

---

## 5. Phase 4 — Recommended Conversion Milestones

Build and verify one thin slice at a time:

1. **Theme:** `colors.toml` + 2–4 curated wallpapers → `omarchy agent look theme` clean → `omarchy theme set`.
2. **Base shell & compositor:** Hyprland blur/rounding/gaps + `omarchy bar` + `omarchy dock` + font/icons.
3. **First bar widget + `PopupCard`:** e.g., Control Center or Media/Island widget.
4. **Spotlight overlay:** `KeyboardPanel` bound to a hotkey via `bindings.lua`.
5. **Launchpad overlay:** Paginated app launcher `KeyboardPanel`.
6. **Optional desktop widgets & theme hooks:** Use `omarchy hook install theme-set <script>` if any companion app needs custom reaction on theme switch.
7. **Cleanup & packaging:** Remove dead prototypes, document keybindings and settings, and keep everything reproducible.

---

## 6. Verification Checklist

Run these checks for every change before calling a milestone done:

- **Theme:**
  ```bash
  omarchy agent look theme ~/.config/omarchy/themes/<slug>
  # Inspect the generated image path by eye
  omarchy theme set "<Theme Display Name>"
  ```
- **Each Plugin:**
  ```bash
  omarchy plugin validate ~/.config/omarchy/plugins/<id>
  omarchy agent look plugin ~/.config/omarchy/plugins/<id>
  # Check alternate states without editing source:
  omarchy agent look plugin ~/.config/omarchy/plugins/<id> --set popupOpen=true
  omarchy bar put <id> --section right
  ```
- **Reload if needed:**
  ```bash
  omarchy-shell shell reloadPlugins
  ```
- **Hyprland:**
  ```bash
  hyprctl reload && hyprctl configerrors
  ```
- **Safety & Behavior:**
  - Verify markup-shaped strings (e.g. `<img src="https://example.invalid/x">`) render literally as plain text.
  - Toggle `omarchy toggle animations` and confirm custom animations snap immediately.
  - Confirm idle CPU/memory stays flat (no runaway timers or polling).
  - Verify clean revert works (`omarchy theme set <fallback-theme>` or remove widget from bar).

---

## 7. Troubleshooting & Recovery

| Symptom | Command |
|---|---|
| Plugin changes did not hot-reload | `omarchy-shell shell reloadPlugins` |
| Shell/bar stuck or broken | `omarchy restart shell` |
| Reset shell config to defaults (asks/backs up first) | `omarchy refresh shell` |
| Reset Hyprland config to defaults (backs up first) | `omarchy refresh hyprland` |
| Collect system diagnostics (no sudo prompt) | `omarchy-debug --no-sudo --print` |
| Discover available CLI commands | `omarchy commands` or `omarchy <group> --help` |
