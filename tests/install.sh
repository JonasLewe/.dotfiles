#!/usr/bin/env bash
# Offline installer regression tests. Run with Bash 3.2 or newer.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-test.XXXXXXXX")"
trap 'rm -rf "$fixture"' EXIT
repo="$fixture/dot files"
home="$fixture/test home"
config="$home/custom config"
brew_bin="$fixture/opt/homebrew/bin"
mkdir -p "$fixture/bin" "$brew_bin" "$repo"/{borders,git,ghostty,nvim,tmux,zsh,man}
mkdir -p "$config/nvim" "$config/nvim.bak" "$config/ghostty" "$home/Library/Application Support/com.mitchellh.ghostty"
cp "$root/git/"{gitconfig,gitignore_global} "$repo/git/"
cp "$root/zsh/"{zprofile,zshrc,zshrc.local.example} "$repo/zsh/"
cp "$root/ghostty/"{config.example,mac.conf,linux.conf} "$repo/ghostty/"
cp "$root/tmux/tmux.conf" "$repo/tmux/"
cp "$root/man/dotfiles.7" "$repo/man/"
cp "$root/borders/bordersrc" "$repo/borders/"

# Redirect system paths inside the copy so even a Mac with both Homebrews,
# a real Ghostty app and an Intel terminal only ever uses the fixture.
# shellcheck disable=SC2016
sed -e 's|/opt/homebrew|$FIXTURE/opt/homebrew|g' \
  -e 's|/usr/local|$FIXTURE/usr/local|g' \
  -e 's|/usr/bin/arch|"$FIXTURE/bin/arch"|g' \
  -e 's| -f /Library/Fonts/| -f "$FIXTURE"/Library/Fonts/|g' \
  -e 's|"/Library/Keyboard Layouts"|"$FIXTURE/Library/Keyboard Layouts"|g' \
  -e 's| /Applications/Ghostty.app| "$FIXTURE/Applications/Ghostty.app"|g' \
  "$root/install.sh" >"$repo/install.sh"

cat >"$fixture/bin/uname" <<'EOF'
#!/bin/sh
case "$1" in
  -s) echo "${TEST_OS:-Darwin}" ;;
  -m) echo "${TEST_ARCH:-arm64}" ;;
esac
EOF
cat >"$fixture/bin/arch" <<'EOF'
#!/bin/sh
[ "$1" = -arm64 ] && [ "$2" = /bin/bash ] || exit 1
echo native >>"$FIXTURE/events"
shift 2
TEST_ARCH=arm64 exec "$TEST_BASH" "$@"
EOF
cat >"$fixture/bin/git" <<'EOF'
#!/bin/bash
if [[ "$1" != clone ]]; then exec "$TEST_GIT" "$@"; fi
dir="${!#}"
mkdir -p "$dir"
plugin="${dir##*/tmux-}"
touch "$dir/$plugin.tmux"
chmod +x "$dir/$plugin.tmux"
echo "clone $plugin" >>"$FIXTURE/events"
EOF
cat >"$brew_bin/brew" <<'EOF'
#!/bin/bash
set -eu
case "$1" in
  --prefix) echo "${TEST_PREFIX:-$FIXTURE/opt/homebrew}" ;;
  list) cat "$FIXTURE/$2" ;;
  install)
    [[ "$HOMEBREW_NO_ASK" == 1 && "$HOMEBREW_NO_INSTALL_UPGRADE" == 1 ]]
    echo "$*" >>"$FIXTURE/events"
    kind="$2"
    shift 2
    if [[ "$1" == --keyboard-layoutdir=* ]]; then
      layouts="${1#*=}"
      [[ "$kind" == --cask && "$layouts" == "$HOME/Library/Keyboard Layouts" ]]
      shift
    fi
    for package in "$@"; do
      if [[ "$package" == python ]]; then
        ln -s "$FIXTURE/bin/python3" "$FIXTURE/opt/homebrew/bin/python3"
        package=python@3.15
      elif [[ "$package" == eurkey-next ]]; then
        resources="$layouts/EurKEY-Next.bundle/Contents/Resources"
        mkdir -p "$resources"
        echo '<keyboard name="EurKEY Next"/>' >"$resources/EurKEY Next.keylayout"
      fi
      echo "$package" >>"$FIXTURE/$kind"
    done ;;
  *) exit 2 ;;
esac
EOF
cat >"$fixture/bin/defaults" <<'EOF'
#!/bin/sh
echo "defaults $*" >>"$FIXTURE/events"
[ "$*" = "read com.apple.HIToolbox AppleCurrentKeyboardLayoutInputSourceID" ] || exit 1
cat "$FIXTURE/input-source"
EOF
cat >"$fixture/bin/nvim" <<'EOF'
#!/bin/bash
if [[ "$1" == --version ]]; then echo "NVIM v${VERSION:-0.13.0}"; exit; fi
[[ "$NVIM_APPNAME" == nvim && "$1" == --headless ]] || exit 2
echo "nvim $DOTFILES_INSTALL" >>"$FIXTURE/events"
if [[ "$DOTFILES_INSTALL" == "${FAIL_PHASE:-}" ]]; then echo "fixture failure" >&2; exit 1; fi
EOF
cat >"$fixture/bin/file" <<'EOF'
#!/bin/sh
case "$BINARY_ARCH" in
  linux) echo "ELF 64-bit LSB executable" ;;
  *) echo "Mach-O 64-bit ${BINARY_ARCH:-arm64} executable" ;;
esac
EOF
cat >"$fixture/bin/ghostty" <<'EOF'
#!/bin/sh
[ "$1" = +validate-config ] && [ -f "$XDG_CONFIG_HOME/ghostty/platform.conf" ]
EOF
cat >"$fixture/bin/pacman" <<'EOF'
#!/bin/sh
[ "$1" = -Qi ] && [ "$2" != hyprland ]
EOF
printf '#!/bin/sh\necho 1\n' >"$fixture/bin/sysctl"
printf '#!/bin/sh\necho "tree-sitter 0.26.1"\n' >"$fixture/bin/tree-sitter"
cat >"$fixture/bin/xcode-select" <<'EOF'
#!/bin/sh
[ -z "$NO_CLT" ]
EOF
printf '#!/bin/sh\nexit 99\n' >"$fixture/bin/chsh"
for tool in tmux zsh cc make curl tar unzip node npm python3 xcrun borders \
  rg fd fzf glab jq ctags w3m lazygit helm k9s pngpaste; do
  printf '#!/bin/sh\nexit 0\n' >"$fixture/bin/$tool"
done
chmod +x "$fixture/bin/"* "$brew_bin/brew"

run_installer() {
  env -i HOME="$home" SHELL=/bin/bash XDG_CONFIG_HOME="$config" TMPDIR="$fixture" \
    PATH="$fixture/bin:/usr/bin:/bin" FIXTURE="$fixture" TEST_GIT="$(command -v git)" TEST_BASH="$BASH" \
    TEST_OS="${TEST_OS:-}" TEST_ARCH="${TEST_ARCH:-}" TEST_PREFIX="${TEST_PREFIX:-}" \
    NO_CLT="${NO_CLT:-}" VERSION="${VERSION:-}" BINARY_ARCH="${BINARY_ARCH:-}" FAIL_PHASE="${FAIL_PHASE:-}" \
    "$BASH" "$repo/install.sh" "$@" </dev/null >"$fixture/log" 2>&1
}

expect_error() {
  local message="$1"
  shift
  if run_installer "$@" || ! grep -Fq "$message" "$fixture/log"; then
    cat "$fixture/log" >&2
    echo "Expected failure containing $message" >&2
    exit 1
  fi
}

touch "$fixture/--cask"
echo com.apple.keylayout.US >"$fixture/input-source"
printf 'ctags\ngit\n' >"$fixture/--formula"
echo old >"$config/nvim/init.lua"
echo previous >"$config/nvim.bak/marker"
echo local >"$home/.zshrc"
ln -s missing "$home/.zprofile"
printf '[user]\n  email = test@example.com\n' >"$home/.gitconfig"
echo 'font-size = 16' >"$home/Library/Application Support/com.mitchellh.ghostty/config"

expect_error 'Unknown flag' --typo
NO_CLT=1 expect_error 'xcode-select --install' --update
TEST_PREFIX="$fixture/usr/local" expect_error 'Intel Homebrew' --update
expect_error 'Missing packages' --check
[[ ! -e "$fixture/events" && ! -L "$home/.zshrc" ]]

TEST_ARCH=x86_64 run_installer --update || {
  cat "$fixture/log"
  exit 1
}
grep -q '^native$' "$fixture/events"
grep -q 'can override' "$fixture/log"
grep -Fxq "install --cask --keyboard-layoutdir=$home/Library/Keyboard Layouts ghostty font-jetbrains-mono-nerd-font eurkey-next" "$fixture/events"
grep -Fq 'com.apple.keylayout.US' "$fixture/log"
grep -Fq 'Select it from the input menu' "$fixture/log"
grep -q 'install --formula .*tree-sitter-cli .*python' "$fixture/events"
if grep -Eq '^(universal-ctags|ghostty)$' "$fixture/--formula"; then exit 1; fi
[[ "$(grep -c '^git$' "$fixture/--formula")" == 1 ]]
[[ "$(cat "$config/nvim.bak.1/init.lua")" == old && -f "$config/nvim.bak/marker" ]]
[[ "$(cat "$home/.zshrc.bak")" == local && -L "$home/.zprofile.bak" ]]
[[ "$config/nvim" -ef "$repo/nvim" && "$config/ghostty/platform.conf" -ef "$repo/ghostty/mac.conf" ]]
[[ "$config/borders" -ef "$repo/borders" ]]
[[ "$(git config --file "$home/.gitconfig.local" user.email)" == test@example.com ]]

# Ghostty on macOS prepends "exec -l" to shell commands. Config validation
# alone accepts a leading PATH assignment, which Bash then tries to execute.
# shellcheck disable=SC2016
ghostty_command="$(sed -n -e 's|/opt/homebrew|$FIXTURE/opt/homebrew|g' \
  -e 's|/usr/local|$FIXTURE/usr/local|g' -e 's/^command = shell://p' "$config/ghostty/platform.conf")"
[[ -n "$ghostty_command" ]]
cat >"$brew_bin/tmux" <<'EOF'
#!/bin/sh
echo "$PATH"
echo "$@"
EOF
chmod +x "$brew_bin/tmux"
finder_path="$fixture/bin:/usr/bin:/bin:/usr/sbin:/sbin:/Applications/Ghostty.app/Contents/MacOS"
env -i HOME="$home" FIXTURE="$fixture" PATH="$finder_path" "$BASH" --noprofile --norc \
  -c "exec -l $ghostty_command" >"$fixture/ghostty-start"
rm "$brew_bin/tmux"
grep -Fxq "$brew_bin:$fixture/opt/homebrew/sbin:$fixture/usr/local/bin:$finder_path" "$fixture/ghostty-start"
grep -Fxq 'new -A -s default' "$fixture/ghostty-start"

echo custom >"$repo/ghostty/config"
echo local >"$home/.zshrc.local"
echo de.felixfoertsch.keyboardlayout.EurKEY-Next.eurkeyv1.2 >"$fixture/input-source"
run_installer --check
grep -Fq 'eurkeyv1.2' "$fixture/log"
if grep -Fq 'Select it from the input menu' "$fixture/log"; then exit 1; fi
run_installer --update
[[ "$(grep -c '^install ' "$fixture/events")" == 2 && "$(grep -c '^clone ' "$fixture/events")" == 2 ]]
[[ "$(cat "$repo/ghostty/config")" == custom && "$(cat "$home/.zshrc.local")" == local ]]
[[ ! -e "$config/nvim.bak.2" ]]

# A stale receipt, an icon or an empty file cannot supply a keyboard layout.
layouts="$home/Library/Keyboard Layouts"
mv "$layouts/EurKEY-Next.bundle" "$fixture/saved.bundle"
touch "$layouts/EurKEY.icns" "$layouts/EurKEY.keylayout"
expect_error 'EurKEY layout files are missing' --check
grep -vx eurkey-next "$fixture/--cask" >"$fixture/casks"
mv "$fixture/casks" "$fixture/--cask"
expect_error 'brew install --cask --keyboard-layoutdir=' --check
grep -q ' eurkey-next$' "$fixture/log"
[[ ! -e "$layouts/EurKEY-Next.bundle" ]]

# Keep manual bundles and older system-wide layouts, even without a receipt.
mv "$fixture/saved.bundle" "$layouts/EurKEY.bundle"
run_installer --update
mv "$layouts/EurKEY.bundle" "$fixture/saved.bundle"
mkdir -p "$fixture/Library/Keyboard Layouts"
echo '<keyboard name="EurKEY"/>' >"$fixture/Library/Keyboard Layouts/EurKEY.keylayout"
rm "$fixture/input-source"
run_installer --check
grep -Fq 'keyboard layout: unknown' "$fixture/log"
run_installer --update
[[ "$(grep -c '^install ' "$fixture/events")" == 2 ]]

# Upgrade a Mac that already has the rest of the dotfiles and still uses US.
rm "$fixture/Library/Keyboard Layouts/EurKEY.keylayout"
echo com.apple.keylayout.US >"$fixture/input-source"
run_installer --update
grep -Fxq "install --cask --keyboard-layoutdir=$layouts eurkey-next" "$fixture/events"
run_installer --check
grep -Fq 'com.apple.keylayout.US' "$fixture/log"
grep -Fq 'Select it from the input menu' "$fixture/log"
[[ "$(grep -c '^install ' "$fixture/events")" == 3 ]]
if grep -E '^defaults ' "$fixture/events" | grep -v '^defaults read '; then exit 1; fi

BINARY_ARCH=x86_64 expect_error 'Intel-only' --check
BINARY_ARCH=linux expect_error 'Linux binary' --check
VERSION=0.11.9 expect_error 'upgrade nvim' --check
FAIL_PHASE=tools expect_error 'fixture failure' --update
mv "$home/.tmux.conf" "$home/.tmux.conf.saved"
expect_error 'does not point' --check
[[ ! -L "$home/.tmux.conf" ]]
reads="$(grep -c '^defaults ' "$fixture/events")"
TEST_OS=Linux run_installer --update
[[ "$config/ghostty/platform.conf" -ef "$repo/ghostty/linux.conf" ]]
TEST_OS=Linux run_installer --check

home="$fixture/server"
config="$home/.config"
mkdir -p "$home"
NO_CLT=1 run_installer --config-only
[[ -L "$config/nvim" && ! -e "$config/ghostty" && ! -e "$home/.local/share/man" ]]
[[ "$(grep -c '^defaults ' "$fixture/events")" == "$reads" && ! -e "$home/Library" ]]
echo "Installer tests passed (Bash $BASH_VERSION)"
