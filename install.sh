#!/usr/bin/env bash
# Bootstraps a new Mac from this dotfiles repo. Safe to re-run.
#
#   ./install.sh
#
# Installs Homebrew and the Brewfile, symlinks the dotfiles into $HOME,
# installs vim-plug and zplug plugins, and loads the iTerm2 profile.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ITERM_PROFILE_GUID="14928F72-1234-4961-84B7-34680DCEED04"

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*"; }

# Symlinks $1 (in the repo) to $2. An existing real file is moved aside to
# $2.backup-<timestamp> rather than overwritten.
link() {
  local src="$DOTFILES/$1" dest="$2"
  if [[ -L $dest && "$(readlink "$dest")" == "$src" ]]; then
    echo "ok       $dest"
    return
  fi
  if [[ -e $dest || -L $dest ]]; then
    local backup="$dest.backup-$(date +%Y%m%d%H%M%S)"
    mv "$dest" "$backup"
    echo "backup   $dest -> $backup"
  fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  echo "linked   $dest -> $src"
}

step "Xcode Command Line Tools"
if xcode-select -p >/dev/null 2>&1; then
  echo "already installed"
else
  xcode-select --install || true
  echo "Finish the Command Line Tools installer, then re-run this script."
  exit 1
fi

step "Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [[ -x $brew_bin ]] && eval "$($brew_bin shellenv)" && break
  done
fi
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [[ -x $brew_bin ]] && eval "$($brew_bin shellenv)" && break
  done
fi
brew --version | head -1

step "Brewfile"
# Some casks need sudo, so this may prompt for your password. A failed
# package shouldn't stop the rest of the setup. --no-upgrade keeps re-runs
# from upgrading packages that are already installed; run `brew upgrade`
# yourself when you want updates.
brew bundle install --no-upgrade --file="$DOTFILES/Brewfile" || warn "brew bundle reported failures (see above)"

step "Dotfiles"
link vimrc  "$HOME/.vimrc"
link asdfrc "$HOME/.asdfrc"
link zshrc  "$HOME/.zshrc"

step "vim-plug"
plug="$HOME/.vim/autoload/plug.vim"
if [[ ! -f $plug ]]; then
  curl -fLo "$plug" --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi
# vim-go's :GoUpdateBinaries fails without Go installed, so don't treat a
# non-zero exit as fatal.
vim -E -s -u "$HOME/.vimrc" +'PlugInstall --sync' +qall || true
echo "$(ls "$HOME/.vim/plugged" | wc -l | tr -d ' ') vim plugins installed"

step "zplug"
# An interactive shell sources ~/.zshrc, which registers the plugins.
zsh -i -c 'zplug check || zplug install'

step "iTerm2 profile"
link iterm2.json "$HOME/Library/Application Support/iTerm2/DynamicProfiles/dotfiles.json"
# Make "Dotfiles" the default profile only if no default is set yet or the
# default is still iTerm2's built-in "Default" profile, so a profile you
# picked yourself is never overridden.
current_guid="$(defaults read com.googlecode.iterm2 "Default Bookmark Guid" 2>/dev/null || true)"
current_name=""
if [[ -n $current_guid ]]; then
  iterm_prefs="$(mktemp)"
  defaults export com.googlecode.iterm2 "$iterm_prefs"
  i=0
  while guid="$(/usr/libexec/PlistBuddy -c "Print :'New Bookmarks':$i:Guid" "$iterm_prefs" 2>/dev/null)"; do
    if [[ $guid == "$current_guid" ]]; then
      current_name="$(/usr/libexec/PlistBuddy -c "Print :'New Bookmarks':$i:Name" "$iterm_prefs")"
      break
    fi
    i=$((i + 1))
  done
  rm -f "$iterm_prefs"
fi
if [[ $current_guid == "$ITERM_PROFILE_GUID" ]]; then
  echo "\"Dotfiles\" is already the default iTerm2 profile"
elif [[ -z $current_guid || $current_name == "Default" ]]; then
  defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "$ITERM_PROFILE_GUID"
  echo "set \"Dotfiles\" as the default iTerm2 profile (restart iTerm2 if it is running)"
else
  echo "keeping your default iTerm2 profile \"${current_name:-$current_guid}\""
fi

step "Done. Open a new terminal to load the zsh config."
