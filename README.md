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

### Optional macOS configuration
- **Borders** — If `borders` is already on PATH, the installer links its HiDPI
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

## Documentation

See `docs/` for guides covering Neovim, native Vim workflows, and the Hyprland setup.
