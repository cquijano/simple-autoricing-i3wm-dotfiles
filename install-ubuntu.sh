#!/usr/bin/env bash
# Ubuntu + Regolith installer for this rice.
# Does not install the Arch i3 config and does not replace Regolith's i3.
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'
ok() { echo -e "${GREEN}✓${NC} $*"; }
warn() { echo -e "${YELLOW}⚠${NC} $*"; }
die() { echo -e "${RED}✗${NC} $*" >&2; exit 1; }

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RICE_DIR=${RICE_DIR:-$SCRIPT_DIR}
DOTFILES_DIR=${DOTFILES_DIR:-$HOME/dotfiles}
EWW_SRC=${EWW_SRC:-$HOME/src/eww}
EWW_TAG=${EWW_TAG:-v0.6.0}

RICE_REPO=${RICE_REPO:-https://github.com/cquijano/simple-autoricing-i3wm-dotfiles.git}
DOTFILES_REPO=${DOTFILES_REPO:-https://github.com/cquijano/dotfiles.git}
RICE_BRANCH=${RICE_BRANCH:-cquijano}
DOTFILES_BRANCH=${DOTFILES_BRANCH:-main}

if [[ -f /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
else
  die "No /etc/os-release; this installer is for Ubuntu."
fi
[[ "${ID:-}" == "ubuntu" || "${ID_LIKE:-}" == *ubuntu* || "${ID_LIKE:-}" == *debian* ]] \
  || die "This installer is for Ubuntu/Debian (found ID=${ID:-unknown}). Use ./install.sh on Arch."

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

clone_or_update() {
  local dir=$1 repo=$2 branch=$3
  if [[ -d "$dir/.git" ]]; then
    git -C "$dir" fetch origin
    git -C "$dir" checkout "$branch"
    git -C "$dir" pull --ff-only origin "$branch" || warn "Could not fast-forward $dir (local changes?)"
    ok "Updated $dir ($branch)"
  else
    mkdir -p "$(dirname "$dir")"
    git clone --branch "$branch" "$repo" "$dir"
    ok "Cloned $repo → $dir"
  fi
}

link_replace() {
  local src=$1 dest=$2
  [[ -e "$src" ]] || die "Missing $src"
  mkdir -p "$(dirname "$dest")"
  if [[ -L "$dest" || -e "$dest" ]]; then
    local have
    have=$(readlink -f "$dest" 2>/dev/null || true)
    local want
    want=$(readlink -f "$src")
    if [[ "$have" == "$want" ]]; then
      ok "Already linked $dest"
      return
    fi
    local bak=${dest}.bak.$(date +%Y%m%d_%H%M%S)
    mv "$dest" "$bak"
    warn "Moved existing $dest → $bak"
  fi
  ln -s "$src" "$dest"
  ok "Linked $dest → $src"
}

echo "================================"
echo "Ubuntu + Regolith rice install"
echo "================================"

sudo apt-get update
sudo apt-get install -y \
  build-essential pkg-config git curl \
  libgtk-3-dev libpango1.0-dev libgdk-pixbuf-2.0-dev \
  libcairo2-dev libglib2.0-dev libdbusmenu-gtk3-dev \
  jq bc network-manager bluez \
  pamixer brightnessctl playerctl cava \
  dunst feh imagemagick rofi picom \
  xdotool xclip x11-utils \
  inotify-tools lm-sensors redshift \
  python3-i3ipc python3-pip pipx \
  pipewire-pulse pulseaudio-utils \
  fonts-noto-color-emoji fonts-font-awesome

if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
fi
export PATH="$HOME/.cargo/bin:$PATH"
ok "rustup/cargo ready"

if command -v eww >/dev/null 2>&1 && [[ "${FORCE_EWW_BUILD:-0}" != 1 ]]; then
  ok "eww already installed: $(eww --version 2>/dev/null | head -n1)"
else
  if [[ ! -d "$EWW_SRC/.git" ]]; then
    git clone --branch "$EWW_TAG" --depth 1 https://github.com/elkowar/eww.git "$EWW_SRC"
  else
    git -C "$EWW_SRC" fetch --tags
    git -C "$EWW_SRC" checkout "$EWW_TAG"
  fi
  (
    cd "$EWW_SRC"
    cargo build --release --no-default-features --features x11
  )
  install -Dm755 "$EWW_SRC/target/release/eww" "$HOME/.local/bin/eww"
  ok "Built eww $EWW_TAG (X11) → ~/.local/bin/eww"
fi

pipx ensurepath >/dev/null 2>&1 || true
if command -v m3wal >/dev/null 2>&1; then
  ok "m3wal already installed"
else
  pipx install m3wal
  ok "Installed m3wal via pipx"
fi

clone_or_update "$RICE_DIR" "$RICE_REPO" "$RICE_BRANCH"
clone_or_update "$DOTFILES_DIR" "$DOTFILES_REPO" "$DOTFILES_BRANCH"

mkdir -p "$HOME/.config" "$HOME/.local/bin" "$HOME/.local/share/fonts" "$HOME/Pictures/Wallpapers"

link_replace "$RICE_DIR/.config/eww" "$HOME/.config/eww"
link_replace "$RICE_DIR/.config/dunst" "$HOME/.config/dunst"
link_replace "$RICE_DIR/.config/picom" "$HOME/.config/picom"
link_replace "$RICE_DIR/.config/m3-colors" "$HOME/.config/m3-colors"
link_replace "$RICE_DIR/.config/rofi" "$HOME/.config/rofi"
link_replace "$DOTFILES_DIR/regolith3/.config/regolith3" "$HOME/.config/regolith3"

chmod +x "$HOME/.config/regolith3/i3/scripts/launch_eww.sh"
find "$HOME/.config/eww" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} \;
if [[ -f "$RICE_DIR/.local/bin/lock" ]]; then
  install -Dm755 "$RICE_DIR/.local/bin/lock" "$HOME/.local/bin/lock"
fi

if [[ -d "$RICE_DIR/fonts" ]]; then
  cp -n "$RICE_DIR"/fonts/* "$HOME/.local/share/fonts/" 2>/dev/null || true
  fc-cache -fv >/dev/null
  ok "Fonts installed"
fi

if [[ -d "$RICE_DIR/Wallpapers" ]]; then
  cp -n "$RICE_DIR"/Wallpapers/* "$HOME/Pictures/Wallpapers/" 2>/dev/null || true
  ok "Wallpapers copied to ~/Pictures/Wallpapers"
fi

PROFILE=$HOME/.profile
if [[ -f "$PROFILE" ]] && grep -q '\.local/bin' "$PROFILE"; then
  ok "~/.local/bin already on PATH in .profile"
else
  printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$PROFILE"
  ok "Added ~/.local/bin to ~/.profile"
fi

WALLPAPER=$(find "$HOME/Pictures/Wallpapers" -type f \( -iname '*.jpg' -o -iname '*.png' \) 2>/dev/null | head -n1 || true)
if command -v m3wal >/dev/null 2>&1 && [[ -n "${WALLPAPER}" ]]; then
  m3wal "$WALLPAPER" --full --skip-gtk || warn "m3wal failed; run it after login"
  ok "Applied theme from $WALLPAPER"
else
  warn "Skip m3wal (no wallpaper or m3wal missing). Later: m3wal ~/Pictures/Wallpapers/foo.jpg --full"
fi

echo
echo "================================"
echo "Done."
echo "================================"
echo "Logout and log in to the Regolith (X11) session."
echo "Eww starts from ~/.config/regolith3/i3/config.d/99_eww"
echo "Check: eww ping && eww open bar"
echo
echo "This did not copy the rice ~/.config/i3 (Regolith provides i3)."
echo "i3lock-color is not in Ubuntu repos; Super+l lock needs that binary if you use it."
