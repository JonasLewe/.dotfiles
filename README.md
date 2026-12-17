# Dotfiles

Cross-platform personal dotfiles for **macOS** and **Arch Linux**. One repo, both platforms.

## What's included

### Shared
- **Neovim** — native LSP completion, Treesitter, Telescope, Trouble, LazyGit, DAP, cyberdream
- **K9s** — Kubernetes terminal UI, also available through Neovim's `:K9s` command
- **tmux** — Vim keybindings, session persistence via resurrect/continuum, no plugin manager
- **zsh** — Plain zsh with vi-mode, no frameworks
- **Ghostty** — GPU-accelerated terminal (platform-specific overrides via symlink)
- **Git** — Minimal gitconfig (email via `~/.gitconfig.local`)

### Linux (Arch / CachyOS)
- **Hyprland** — Tiling Wayland compositor (+ Waybar, Rofi, Dunst)

### macOS
- **EurKEY** — [Select the installed layout](#macos-keyboard-and-desktops)
  and set up Caps Lock and four desktop shortcuts once per Mac.
- **Borders** (optional) — If `borders` is already on PATH, the installer links its HiDPI
  configuration. Installing and starting the service remain optional.

Philosophy: **vanilla first** — learn native features before adding plugins.

tmux saves sessions every 15 minutes and restores them when the tmux server starts.
Save manually with `Ctrl+a`, then `Ctrl+s`; restore with `Ctrl+a`, then `Ctrl+r`.
Layouts and working directories are restored; running programs are restarted only where supported, not resumed from memory.

## Installation

On a new Mac, install the Xcode Command Line Tools with `xcode-select --install`
and wait for them to finish. Install [Homebrew](https://brew.sh/) using its
[standard prefix](https://docs.brew.sh/Installation) (`/opt/homebrew` on Apple
Silicon). On Arch Linux, the installer uses pacman.

```bash
git clone https://github.com/JonasLewe/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh
./install.sh --check
```

Run as your regular user. The first run asks before replacing existing configs.
It preserves the previous files, directories and symlinks alongside their
replacements as `.bak`, `.bak.1`, etc. Review those backups for local settings.
Keep credentials and machine-specific Git settings in `~/.gitconfig.local` and
local shell settings in `~/.zshrc.local`.

| Command | Behavior |
| --- | --- |
| `./install.sh --update` | Skip installer prompts, back up conflicts, install missing packages, restore Neovim plugin pins and repair native extensions. |
| `./install.sh --check` | Check dependencies, links, terminal configuration and Neovim tools without installing packages or replacing links. |
| `./install.sh --config-only` | Set up a pre-provisioned server, including tmux and Neovim plugins. Skip system packages and desktop configuration. |

After a successful run, open a new login shell and restart Ghostty. Run
`man 7 dotfiles` for the local reference. To run the offline installer tests,
use `bash tests/install.sh`.

### Apple Silicon

The installer switches out of Rosetta, prefers native Homebrew and checks the
architecture of the main tools. It accepts a manually installed Ghostty app
in `/Applications` or `~/Applications`. Ghostty launches tmux with Homebrew on
PATH even when opened from Finder. [Ghostty loads macOS settings last](https://ghostty.org/docs/config).
If your terminal looks different, check for overrides in
`~/Library/Application Support/com.mitchellh.ghostty/`.

Neovim needs version 0.12 or newer, the Tree-sitter CLI 0.26.1 or newer and
Python 3.11+ for the configured Mason tools. On failure the installer prints
the failing phase and its log path. Fix the reported problem and rerun
`./install.sh --update`.

### macOS keyboard and desktops

#### Select EurKEY

On an existing Mac, run `./install.sh --update` after pulling. The installer
keeps existing EurKEY layouts in `~/Library/Keyboard Layouts` or
`/Library/Keyboard Layouts`. Otherwise it installs the
[EurKEY Next bundle](https://formulae.brew.sh/cask/eurkey-next) for your user.
Homebrew may ask for an administrator password to refresh the keyboard cache.
The layouts require no background service.

1. Restart the Mac after the first installation. US can remain selected until
   you [add and select the new input source](https://support.apple.com/de-de/guide/mac-help/mchlp1406/mac).
2. Open **Systemeinstellungen → Tastatur → Texteingabe → Bearbeiten → +**.
   Search for `EurKEY` under **Englisch**. Choose **EurKEY v1.2** for the
   [classic layout](https://github.com/felixfoertsch/EurKEY-Next#versions)
   that Linux `eu` is based on, or **EurKEY Next** for the newer variant.
3. Click **Hinzufügen** and select that same layout in the input menu in the
   menu bar. Keep US as a fallback. If apps switch back to US, turn off
   **Automatisch zur Eingabequelle eines Dokuments wechseln** in **Texteingabe**.
4. In TextEdit, try `⌥A`, `⌥O`, `⌥U` and `⌥S`. Expect **ä ö ü ß**.
   If only Ghostty behaves differently, check that `macos-option-as-alt = false`
   in the active Ghostty configuration.

`./install.sh --check` verifies the layout files and reports the keyboard
layout ID saved by macOS when available. It leaves the selection to you.

#### Caps Lock and Mission Control

macOS handles these shortcuts directly. No yabai, skhd, Raycast, AeroSpace
or Karabiner installation is needed.

1. In **Systemeinstellungen → Tastatur → Tastaturkurzbefehle → Sondertasten**,
   select the keyboard and set [**Feststelltaste → Control (⌃)**](https://support.apple.com/de-de/guide/mac-help/mchlp1011/mac).
   Leave Control unchanged. Repeat for external keyboards as needed.
2. Press `⌃↑` and click **+** at the top right until you have
   [four desktops](https://support.apple.com/de-de/guide/mac-help/mh14112/mac).
   Each desktop must exist before its shortcut appears.
3. In **Tastatur → Tastaturkurzbefehle → Mission Control**, expand the
   **Mission Control** row. Enable **Zu Schreibtisch 1 wechseln** through
   **Zu Schreibtisch 4 wechseln** with `⌃1`, `⌃2`, `⌃3` and `⌃4`.
4. In [**Schreibtisch & Dock → Mission Control**](https://support.apple.com/de-de/guide/mac-help/mchlp1119/mac),
   turn off **Spaces automatisch anhand der letzten Verwendung ausrichten**
   to keep the order fixed. Leave app switching to the Space with open windows
   enabled. For independent external displays, enable **Displays verwenden
   verschiedene Spaces**.

Test `Caps Lock + 2` and `Caps Lock + 1`. If only the physical Control key
works, check the selected keyboard and any existing Raycast Hyper Key mapping.

## Documentation

See `docs/` for guides covering Neovim, native Vim workflows, and the Hyprland setup.
