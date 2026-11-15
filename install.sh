#!/bin/sh
# t2pr installer: one command, one clone (the engine).
#
#   gh api -H 'Accept: application/vnd.github.raw' repos/pbabu0192/t2pr/contents/install.sh | sh
#
# It finds the newest release, asks you, clones it to ~/.t2pr/engine, puts t2pr, kickoff and prsum
# on your PATH, and prints the next step. Run it again any time: it does only what is missing.
# Env: T2PR_SOURCE (git URL or path), T2PR_ENGINE_DIR, T2PR_BIN_DIR, T2PR_YES=1 (answer yes; tests).
set -eu

src=${T2PR_SOURCE:-https://github.com/pbabu0192/t2pr.git}
engine=${T2PR_ENGINE_DIR:-$HOME/.t2pr/engine}
bin=${T2PR_BIN_DIR:-$HOME/.local/bin}

die() { echo "❌ $*" >&2; exit 1; }
tilde() { case $1 in "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;; *) printf '%s\n' "$1" ;; esac; }
# This script arrives on stdin (… | sh), so answers come from the terminal.
ask() { # <question> <default y|n>
  [ "${T2PR_YES:-0}" = 1 ] && return 0
  printf '❓ %s ' "$1"
  a=''
  if [ -r /dev/tty ]; then read -r a < /dev/tty || a=''; fi
  case ${a:-$2} in y|Y|yes) return 0 ;; *) return 1 ;; esac
}

echo "🧰 t2pr installer"

# 1. Tools
for c in git python3; do command -v "$c" >/dev/null 2>&1 || die "install $c first, then run this again"; done
for c in copilot gh; do
  if command -v "$c" >/dev/null 2>&1; then echo "  ✅ $c"; else echo "  ⚠️  $c not found: needed for ticket sessions (see PREREQUISITES.md)"; fi
done

# 2. Already installed: nothing to download. A git folder without files (an earlier install that
#    stopped) is repaired: the newest release is checked out into it.
repair=0
if [ -d "$engine/.git" ] && [ -x "$engine/scripts/t2pr" ]; then
  echo "  ✅ engine already installed: $(tilde "$engine")"
else
  if [ -d "$engine/.git" ]; then
    echo "  🔧 $(tilde "$engine") is incomplete (an earlier install stopped); repairing it"
    repair=1
  elif [ -e "$engine" ]; then
    die "$engine exists but is not a t2pr engine; move it away, then run this again"
  fi
  # 3. Access to a private GitHub repo goes through gh's login.
  if ! git ls-remote -q "$src" >/dev/null 2>&1; then
    case $src in
      https://github.com/*)
        command -v gh >/dev/null 2>&1 || die "cannot read $src; install gh and run: gh auth login"
        echo "  🔑 git has no GitHub login for $src"
        ask "Let gh log git in to GitHub (gh auth setup-git)? [Y/n]" y || die "not installed; run: gh auth setup-git"
        gh auth setup-git
        git ls-remote -q "$src" >/dev/null 2>&1 || die "still cannot read $src; run: gh auth login"
        ;;
      *) die "cannot read $src" ;;
    esac
  fi

  # 4. Newest release
  latest=$(git ls-remote --tags --refs "$src" 'v*' | sed 's#.*refs/tags/##' |
    awk -F. '/^v[0-9]+\.[0-9]+\.[0-9]+$/ { v = substr($1, 2); printf "%06d%06d%06d %s\n", v, $2, $3, $0 }' |
    sort | tail -n 1 | cut -d' ' -f2)
  [ -n "$latest" ] || die "no release found in $src"
  echo "  📦 newest release: $latest"
  ask "Install t2pr $latest to $(tilde "$engine")? [Y/n]" y || die "not installed"

  if [ "$repair" -eq 1 ]; then
    git -C "$engine" fetch -q "$src" '+refs/tags/*:refs/tags/*' || die "could not download $src"
    git -C "$engine" -c advice.detachedHead=false checkout -q -f --detach "refs/tags/$latest"
  else
    mkdir -p "$(dirname "$engine")"
    [ -t 1 ] && printf '  ⏳ downloading t2pr %s…' "$latest"
    git clone -q --no-checkout "$src" "$engine" || die "could not download $src"
    [ -t 1 ] && printf '\r\033[K' || true
    git -C "$engine" -c advice.detachedHead=false checkout -q --detach "refs/tags/$latest" ||
      { rm -rf "$engine"; die "could not check out $latest"; }
  fi
  echo "  ✅ engine $latest → $(tilde "$engine")"
fi

# 5. Record the engine, then the commands (t2pr, kickoff, prsum) and the next step.
T2PR_ENGINE_DIR=$engine "$engine/scripts/t2pr" engine "$(git -C "$engine" describe --tags --exact-match 2>/dev/null || git -C "$engine" rev-parse HEAD)" --yes >/dev/null
echo
if [ "${T2PR_YES:-0}" = 1 ]; then
  "$engine/scripts/t2pr" install --yes "$bin"
elif [ -r /dev/tty ]; then
  "$engine/scripts/t2pr" install "$bin" < /dev/tty
else
  "$engine/scripts/t2pr" install "$bin"
fi
