#!/usr/bin/env bash

# Keep this compatible with macOS /bin/bash (3.2).

set -eo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
OS="$(uname -s)"
ARCH="$(uname -m)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
UPDATE_MODE=false
CONFIG_ONLY=false
CHECK_ONLY=false
INSTALL_RICE=false

MAC_FORMULAE=(
  neovim tmux zsh git ripgrep fd node fzf glab jq w3m
  lazygit helm k9s tree-sitter-cli pngpaste
)

ARCH_PACKAGES=(
  neovim tmux zsh ghostty git ripgrep fd ctags libfido2 nodejs npm w3m
  lazygit helm k9s base-devel tree-sitter-cli wl-clipboard python unzip
  ttf-jetbrains-mono-nerd
)

RICE_PACKAGES=(
  hyprland waybar rofi-wayland dunst hyprpaper hyprlock hypridle
  brightnessctl playerctl grim slurp wl-clip-persist breeze-icons
  networkmanager networkmanager-dmenu
)

REQUIRED_COMMANDS=(git nvim tmux zsh tree-sitter cc make curl tar unzip node npm python3)

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: ./install.sh [--update] [--config-only] [--check]
  --update       Install missing tools without installer prompts. Back up conflicts.
  --config-only  Use pre-installed tools, skip system packages and desktop configs.
  --check        Verify the installation without installing or relinking anything.
EOF
}

parse_args() {
  local arg
  for arg in "$@"; do
    case "$arg" in
    --update)
      UPDATE_MODE=true
      ;;
    --config-only)
      CONFIG_ONLY=true
      UPDATE_MODE=true
      ;;
    --check)
      CHECK_ONLY=true
      UPDATE_MODE=true
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "Unknown flag: $arg"
      ;;
    esac
  done
}

link_config() {
  local src="$1" dst="$2" backup="" suffix=0

  [[ -e "$src" ]] || die "Missing configuration: $src"
  if [[ "$dst" -ef "$src" ]]; then
    echo "✅ $dst (already linked)"
    return
  fi
  if [[ "$CHECK_ONLY" == true ]]; then
    die "$dst does not point to $src"
  fi

  if [[ -e "$dst" ]] || [[ -L "$dst" ]]; then
    if [[ "$UPDATE_MODE" == false ]]; then
      read -r -p "$dst exists. Back up and replace? [y/N] "
      if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Skipping $dst"
        return
      fi
    fi
    backup="$dst.bak"
    while [[ -e "$backup" || -L "$backup" ]]; do
      suffix=$((suffix + 1))
      backup="$dst.bak.$suffix"
    done
    mv "$dst" "$backup"
    echo "Backed up $dst to $backup"
  fi

  mkdir -p "$(dirname "$dst")"
  if ! ln -s "$src" "$dst"; then
    if [[ -n "$backup" && ! -e "$dst" && ! -L "$dst" ]]; then
      mv "$backup" "$dst"
    fi
    die "Could not link $dst"
  fi
  echo "$dst -> $src"
}

install_pacman_packages() {
  local package
  for package in "$@"; do
    if pacman -Qi "$package" &>/dev/null; then
      echo "✅ $package already installed"
    elif [[ "$CHECK_ONLY" == true ]]; then
      die "Missing pacman package: $package"
    else
      echo "📥 Installing $package..."
      sudo pacman -S --noconfirm "$package"
    fi
  done
}

prepare_macos() {
  if [[ "$ARCH" == x86_64 && "$(sysctl -in sysctl.proc_translated 2>/dev/null)" == 1 ]]; then
    echo "Restarting the installer natively on Apple Silicon..."
    exec /usr/bin/arch -arm64 /bin/bash "$DOTFILES_DIR/install.sh" "$@"
  fi

  # A fresh Terminal session may not have sourced brew shellenv yet.
  if [[ "$ARCH" == arm64 && -x /opt/homebrew/bin/brew ]]; then
    export PATH="/opt/homebrew/bin:$PATH"
  elif [[ "$ARCH" == x86_64 && -x /usr/local/bin/brew ]]; then
    export PATH="/usr/local/bin:$PATH"
  fi
  [[ "$CONFIG_ONLY" == false ]] || return 0

  # Telescope's native extension and Treesitter both compile C code.
  if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
    die "Install the Xcode Command Line Tools with xcode-select --install, then retry."
  fi
  command -v brew >/dev/null || die "Homebrew is required. Install it from https://brew.sh and retry."
  BREW_PREFIX="$(brew --prefix)"
  if [[ "$ARCH" == arm64 && "$BREW_PREFIX" == /usr/local ]]; then
    die "Intel Homebrew detected. Install native Homebrew in /opt/homebrew from https://brew.sh."
  fi
  export PATH="$BREW_PREFIX/bin:$BREW_PREFIX/sbin:$PATH"
  echo "Homebrew: $BREW_PREFIX ($ARCH)"

  # --update must never prompt for package confirmation or upgrade existing tools.
  export HOMEBREW_NO_INSTALL_UPGRADE=1
  if [[ "$UPDATE_MODE" == true ]]; then
    export HOMEBREW_NO_ASK=1
  fi
}

has_eurkey_layout() (
  local dir layout
  # The old cask installed a standalone file. Current releases use a bundle.
  shopt -s nullglob nocaseglob
  for dir in "$HOME/Library/Keyboard Layouts" "/Library/Keyboard Layouts"; do
    for layout in "$dir"/EurKEY*.keylayout "$dir"/*.bundle/Contents/Resources/EurKEY*.keylayout; do
      if [[ -f "$layout" && -s "$layout" ]]; then return 0; fi
    done
  done
  return 1
)

install_brew_packages() {
  local kind="$1" installed package args
  local missing=() options=()
  shift
  installed="$(brew list "$kind" -1)"
  for package in "$@"; do
    if grep -Fxq "$package" <<<"$installed"; then
      continue
    fi
    case "$package" in
    universal-ctags)
      # Both formulae provide the same executable and conflict with one another.
      if grep -Fxq ctags <<<"$installed"; then continue; fi
      ;;
    python)
      # brew list prints the versioned formula name behind the python alias.
      if [[ -x "$BREW_PREFIX/bin/python3" ]]; then continue; fi
      ;;
    ghostty)
      if [[ -d /Applications/Ghostty.app || -d "$HOME/Applications/Ghostty.app" ]] ||
        grep -Fxq ghostty@tip <<<"$installed"; then continue; fi
      ;;
    font-jetbrains-mono-nerd-font)
      if [[ -f "$HOME/Library/Fonts/JetBrainsMonoNerdFont-Regular.ttf" ||
        -f /Library/Fonts/JetBrainsMonoNerdFont-Regular.ttf ]]; then continue; fi
      ;;
    eurkey-next)
      if has_eurkey_layout; then continue; fi
      options+=("--keyboard-layoutdir=$HOME/Library/Keyboard Layouts")
      ;;
    esac
    missing+=("$package")
  done
  ((${#missing[@]})) || return 0
  if [[ "$CHECK_ONLY" == true ]]; then
    printf -v args ' %q' "$kind" "${options[@]}" "${missing[@]}"
    die "Missing packages. Run brew install$args"
  fi
  brew install "$kind" "${options[@]}" "${missing[@]}"
}

verify_commands() {
  local name binary description
  if [[ "$OS" == Darwin && "$CONFIG_ONLY" == false ]]; then
    REQUIRED_COMMANDS+=(rg fd fzf glab jq ctags w3m lazygit helm k9s pngpaste)
  fi
  for name in "${REQUIRED_COMMANDS[@]}"; do
    if ! command -v "$name" >/dev/null; then
      if [[ "$CONFIG_ONLY" == true && "$CHECK_ONLY" == false ]]; then
        echo "⚠️  $name missing on this server" >&2
      else
        die "$name is missing from PATH"
      fi
    fi
  done
  if [[ "$CONFIG_ONLY" == true && "$CHECK_ONLY" == false ]]; then
    return
  fi

  if [[ "$OS" == Darwin && "$ARCH" == arm64 ]]; then
    for name in nvim tmux node python3 tree-sitter; do
      binary="$(command -v "$name")"
      description="$(file -Lb "$binary")"
      if [[ "$description" == ELF* ]]; then
        die "$binary is a Linux binary. Reinstall $name with native Homebrew."
      elif [[ "$description" == *Mach-O* && "$description" != *arm64* ]]; then
        die "$binary is Intel-only. Reinstall $name with native Homebrew."
      fi
    done
  fi

  # nvim-treesitter's main branch requires Neovim 0.12 and CLI 0.26.1.
  # Mason creates virtual environments for Black and debugpy.
  python3 -c 'import sys, venv; sys.exit(sys.version_info < (3, 11))' ||
    die "Mason requires Python 3.11+ with venv for the configured tools."
  verify_version nvim 12 0
  verify_version tree-sitter 26 1
}

verify_version() {
  local output
  output="$("$1" --version)"
  if [[ "$output" =~ ([0-9]+)\.([0-9]+)\.([0-9]+) ]]; then
    if ((BASH_REMATCH[1] > 0 || BASH_REMATCH[2] > $2 || (BASH_REMATCH[2] == $2 && BASH_REMATCH[3] >= $3))); then
      return
    fi
  fi
  die "Please upgrade $1 to 0.$2.$3 or newer before running the installer."
}

install_packages() {
  if [[ "$CONFIG_ONLY" == true ]]; then
    return
  fi

  case "$OS" in
  Darwin)
    echo "=== macOS packages ==="
    install_brew_packages --formula "${MAC_FORMULAE[@]}" universal-ctags python
    install_brew_packages --cask ghostty font-jetbrains-mono-nerd-font eurkey-next
    has_eurkey_layout || die "EurKEY layout files are missing. Run brew reinstall --cask --keyboard-layoutdir=\"\$HOME/Library/Keyboard Layouts\" eurkey-next"
    ;;
  Linux)
    command -v pacman &>/dev/null || {
      echo "❌ Linux installation requires an Arch-based system with pacman"
      exit 1
    }
    echo "=== Arch Linux packages ==="
    install_pacman_packages "${ARCH_PACKAGES[@]}"

    if [[ "$UPDATE_MODE" == true ]]; then
      if pacman -Qi hyprland &>/dev/null; then
        INSTALL_RICE=true
      fi
    else
      read -r -p "🎨 Install Hyprland + rice tools? (y/n) "
      if [[ $REPLY =~ ^[Yy]$ ]]; then
        INSTALL_RICE=true
      fi
    fi

    if [[ "$INSTALL_RICE" == true ]]; then
      echo "=== Hyprland and rice packages ==="
      install_pacman_packages "${RICE_PACKAGES[@]}"
    fi
    ;;
  *)
    echo "❌ Unsupported operating system: $OS"
    exit 1
    ;;
  esac
}

link_configs() {
  echo "=== Linking configurations ==="
  link_config "$DOTFILES_DIR/nvim" "$CONFIG_HOME/nvim"
  link_config "$DOTFILES_DIR/tmux/tmux.conf" "$HOME/.tmux.conf"
  link_config "$DOTFILES_DIR/zsh/zshrc" "$HOME/.zshrc"
  link_config "$DOTFILES_DIR/zsh/zprofile" "$HOME/.zprofile"
  link_config "$DOTFILES_DIR/git/gitconfig" "$HOME/.gitconfig"
  link_config "$DOTFILES_DIR/git/gitignore_global" "$HOME/.gitignore_global"

  if [[ "$CONFIG_ONLY" == true ]]; then
    return
  fi

  link_config "$DOTFILES_DIR/man/dotfiles.7" "$HOME/.local/share/man/man7/dotfiles.7"
  link_config "$DOTFILES_DIR/ghostty" "$CONFIG_HOME/ghostty"
  if [[ "$CONFIG_HOME/ghostty" -ef "$DOTFILES_DIR/ghostty" ]]; then
    setup_ghostty
  fi
  if [[ "$OS" == Darwin ]] && command -v borders >/dev/null; then
    link_config "$DOTFILES_DIR/borders" "$CONFIG_HOME/borders"
  fi

  if [[ "$INSTALL_RICE" == true ]]; then
    link_config "$DOTFILES_DIR/hyprland" "$CONFIG_HOME/hypr"
    link_config "$DOTFILES_DIR/waybar" "$CONFIG_HOME/waybar"
    link_config "$DOTFILES_DIR/rofi" "$CONFIG_HOME/rofi"
    link_config "$DOTFILES_DIR/networkmanager-dmenu" "$CONFIG_HOME/networkmanager-dmenu"
    link_config "$DOTFILES_DIR/dunst" "$CONFIG_HOME/dunst"
  fi
}

setup_ghostty() {
  local dir="$DOTFILES_DIR/ghostty" platform=linux binary=ghostty app override diagnostics
  if [[ ! -f "$dir/config" && ! -f "$dir/config.ghostty" ]]; then
    if [[ "$CHECK_ONLY" == true || -L "$dir/config" || -e "$dir/config" ]]; then
      die "Expected a regular Ghostty configuration in $dir"
    fi
    cp "$dir/config.example" "$dir/config"
  fi
  if [[ "$OS" == Darwin ]]; then
    platform=mac
    # The Homebrew cask installs an app bundle without a bin/ghostty link.
    for app in /Applications/Ghostty.app "$HOME/Applications/Ghostty.app"; do
      if [[ -x "$app/Contents/MacOS/ghostty" ]]; then
        binary="$app/Contents/MacOS/ghostty"
        break
      fi
    done
    for override in "$HOME/Library/Application Support/com.mitchellh.ghostty"/{config.ghostty,config}; do
      if [[ -f "$override" ]] && grep -Eq '^[[:space:]]*[^#[:space:]]' "$override"; then
        echo "⚠️  $override can override the linked Ghostty configuration." >&2
      fi
    done
  fi
  link_config "$dir/$platform.conf" "$dir/platform.conf"
  # Capture both streams. Ghostty can truncate a redirected installer log.
  if ! diagnostics="$("$binary" +validate-config 2>&1)"; then
    die "Invalid Ghostty configuration: $diagnostics"
  fi
}

check_tmux() (
  # Parse without executing the plugins or touching the user's running server.
  # A short path also stays within the macOS Unix socket length limit.
  local dir
  dir="$(mktemp -d /tmp/dotfiles-tmux.XXXXXXXX)"
  trap 'rm -f "$dir/check.sock"; rmdir "$dir"' EXIT
  tmux -S "$dir/check.sock" -f /dev/null start-server \; source-file -n "$HOME/.tmux.conf"
)

install_tmux_plugins() {
  local plugin dir
  [[ "$HOME/.tmux.conf" -ef "$DOTFILES_DIR/tmux/tmux.conf" ]] || return 0
  if command -v tmux >/dev/null; then
    check_tmux
  fi
  if [[ "$CONFIG_ONLY" == true && "$CHECK_ONLY" == false ]] && ! command -v git >/dev/null; then
    echo "Skipping tmux plugins because Git is missing." >&2
    return
  fi
  for plugin in tmux-resurrect tmux-continuum; do
    dir="$HOME/.tmux/plugins/$plugin"
    if [[ ! -e "$dir" && ! -L "$dir" && "$CHECK_ONLY" == false ]]; then
      mkdir -p "$HOME/.tmux/plugins"
      git clone --depth 1 "https://github.com/tmux-plugins/$plugin" "$dir"
    fi
    [[ -x "$dir/${plugin#tmux-}.tmux" ]] || die "Missing or incomplete tmux plugin: $dir"
  done
}

install_neovim() {
  local stage log
  local stages=(bootstrap plugins tools)
  [[ "$CONFIG_HOME/nvim" -ef "$DOTFILES_DIR/nvim" ]] || return 0
  if ! command -v nvim >/dev/null; then
    echo "Skipping Neovim because nvim is missing." >&2
    return
  fi
  if [[ "$CHECK_ONLY" == true ]]; then
    stages=(check)
  fi

  # Each phase starts with the plugin versions installed by the previous one.
  # If init.lua or the Lua entry point fails, the final command exits nonzero.
  for stage in "${stages[@]}"; do
    echo "=== Neovim: $stage ==="
    log="$(mktemp "${TMPDIR:-/tmp}/dotfiles-nvim-$stage.XXXXXXXX")"
    if ! NVIM_APPNAME=nvim DOTFILES_INSTALL="$stage" GIT_TERMINAL_PROMPT=0 \
      nvim --headless -i NONE -n "+lua require('jlewe.install').run()" "+cquit 1" >"$log" 2>&1; then
      tail -n 20 "$log" >&2
      echo >&2
      die "Neovim $stage failed. Log: $log"
    fi
    rm -f "$log"
  done
}

report_ssh_config() {
  if [[ -e "$HOME/.ssh/config" ]]; then
    echo "✅ SSH config already exists"
  else
    echo "SSH config is machine-local. Copy ssh/config.example manually if needed."
  fi
}

report_macos_keyboard() {
  local current
  # A layout on disk still needs to be added and selected in System Settings.
  current="$(defaults read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID 2>/dev/null || true)"
  echo "EurKEY installed. macOS reports keyboard layout: ${current:-unknown}"
  if ! grep -qi eurkey <<<"$current"; then
    echo "After first install, restart your Mac. Add EurKEY under System Settings > Keyboard > Text Input > Edit > +."
    echo "Select it from the input menu in the menu bar. See README.md for Caps Lock and desktop shortcuts."
  fi
}

setup_local_configs() (
  local git_email="$1"
  umask 077
  if [[ ! -e "$HOME/.zshrc.local" && ! -L "$HOME/.zshrc.local" ]]; then
    cp "$DOTFILES_DIR/zsh/zshrc.local.example" "$HOME/.zshrc.local"
  fi

  if [[ -e "$HOME/.gitconfig.local" || -L "$HOME/.gitconfig.local" ]]; then
    return
  fi
  if [[ -z "$git_email" && "$UPDATE_MODE" == false ]]; then
    read -r -p "Git email address (optional): " git_email
  fi
  if [[ -n "$git_email" ]]; then
    git config --file "$HOME/.gitconfig.local" user.email "$git_email"
  else
    touch "$HOME/.gitconfig.local"
    echo "Set your Git email with git config --file ~/.gitconfig.local user.email you@example.com"
  fi
)

set_default_shell() {
  local target
  if [[ "${SHELL##*/}" == zsh ]] || ! command -v zsh >/dev/null; then
    return
  fi
  target="$(command -v zsh)"
  if [[ "$OS" == Darwin ]]; then
    # macOS trusts the system Zsh in /etc/shells.
    target=/bin/zsh
  fi
  if [[ "$UPDATE_MODE" == true ]] || ! command -v chsh >/dev/null; then
    echo "To make zsh your login shell, run chsh -s $target"
    return
  fi
  read -r -p "Set $target as your login shell? [y/N] "
  if [[ $REPLY =~ ^[Yy]$ ]]; then
    chsh -s "$target"
  fi
}

main() {
  local git_email=""
  parse_args "$@"
  [[ "$HOME" == /* && "$HOME" != / ]] || die "Expected an absolute home directory."
  [[ "$CONFIG_HOME" == /* ]] || die "XDG_CONFIG_HOME must be absolute."
  echo "Dotfiles: $DOTFILES_DIR ($OS)"
  if [[ "$OS" == Darwin ]]; then
    prepare_macos "$@"
  fi
  install_packages
  verify_commands

  if [[ "$CHECK_ONLY" == false && ! -e "$HOME/.gitconfig.local" ]]; then
    git_email="$(git config --global --get user.email 2>/dev/null || true)"
  fi
  link_configs
  if [[ "$CHECK_ONLY" == false ]]; then
    setup_local_configs "$git_email"
  fi
  if command -v git >/dev/null; then
    git config --global --includes --list >/dev/null
  fi
  if command -v zsh >/dev/null; then
    zsh -fn "$HOME/.zprofile"
    zsh -fn "$HOME/.zshrc"
    if [[ -f "$HOME/.zshrc.local" ]]; then
      zsh -fn "$HOME/.zshrc.local"
    fi
  fi
  install_tmux_plugins
  install_neovim
  report_ssh_config
  if [[ "$CHECK_ONLY" == true ]]; then
    echo "Installation checks passed."
  else
    set_default_shell
    echo "Dotfiles installed. Start a new login shell."
  fi
  if [[ "$OS" == Darwin && "$CONFIG_ONLY" == false ]]; then
    report_macos_keyboard
  fi
}

main "$@"
