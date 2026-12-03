# Shared POSIX environment for zsh AND bash.
#
# Sourced by ~/.zprofile (zsh login) and ~/.profile / ~/.bashrc (bash servers),
# so PATH and tool env are identical across shells and machines. Keep this file
# STRICTLY POSIX -- no zsh/fish-isms (no `typeset`, no arrays, no `fish_add_path`).

# Source-once guard (per shell process; not exported, so children re-derive).
[ -n "${__ENV_SH_DONE:-}" ] && return
__ENV_SH_DONE=1

# --- Homebrew (macOS or Linuxbrew). Sets HOMEBREW_PREFIX/MANPATH + brew bin. ---
# macOS: `brew shellenv`'s output written out, since running brew costs ~40ms on
# every login. The zsh fpath line it also prints lives in dot_zshrc.
if [ -x /opt/homebrew/bin/brew ]; then
  export HOMEBREW_PREFIX=/opt/homebrew HOMEBREW_CELLAR=/opt/homebrew/Cellar HOMEBREW_REPOSITORY=/opt/homebrew
  PATH="/opt/homebrew/bin:/opt/homebrew/sbin${PATH+:$PATH}"; export PATH
  [ -z "${MANPATH-}" ] || { export MANPATH="${MANPATH%"${MANPATH##*[!:]}"}"; export MANPATH=":${MANPATH#"${MANPATH%%[!:]*}"}"; }
  export INFOPATH="/opt/homebrew/share/info:${INFOPATH:-}"
elif [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

# --- PATH: ~/bin > ~/.local/bin > mise shims > cargo > everything else. ---
# Iterate lowest-priority first; each prepend pushes earlier entries ahead.
# Every PATH edit lives here, ahead of `mise activate` in the rc files, so mise's
# tool paths still land first (`mise doctor` warns about anything added later).
for _dir in "$HOME/.cargo/bin" "$HOME/.local/share/mise/shims" "$HOME/.local/bin" "$HOME/bin"; do
  case ":$PATH:" in
    *":$_dir:"*) ;;                                  # already present
    *) [ -d "$_dir" ] && PATH="$_dir:$PATH" ;;
  esac
done
unset _dir
export PATH

# --- Omarchy: OMARCHY_PATH (+ its PATH tweaks) for every shell, zsh included.
# Omarchy wires this into bash and the Hyprland session only. Sourced AFTER the
# loop above: it appends mise shims + ~/.local/bin when missing, and the loop
# skips dirs that are already present, so the other order would demote them.
[ -r /usr/share/omarchy/default/bash/env-bootstrap ] && . /usr/share/omarchy/default/bash/env-bootstrap

# uv writes ~/.local/bin/env (POSIX) with its own PATH wiring.
[ -f "$HOME/.local/bin/env" ] && . "$HOME/.local/bin/env"

# LM Studio CLI (lms).
[ -d "$HOME/.lmstudio/bin" ] && PATH="$PATH:$HOME/.lmstudio/bin" && export PATH

# pnpm global bin (different default path per OS; corepack honors PNPM_HOME).
if [ -z "${PNPM_HOME:-}" ]; then
  case "$(uname -s)" in
    Darwin) PNPM_HOME="$HOME/Library/pnpm" ;;
    *)      PNPM_HOME="$HOME/.local/share/pnpm" ;;
  esac
fi
export PNPM_HOME
# Newer pnpm puts global bins in $PNPM_HOME/bin; older installs left them in the root.
for _dir in "$PNPM_HOME" "$PNPM_HOME/bin"; do
  case ":$PATH:" in *":$_dir:"*) ;; *) [ -d "$_dir" ] && PATH="$_dir:$PATH" ;; esac
done
unset _dir
export PATH

# --- 1Password SSH agent.
# Prefer the 1Password agent over the GNOME keyring agent so that git commit
# signing (via ssh-keygen -> SSH agent) can trigger the system-auth unlock
# dialog when the app is locked, rather than failing silently.
# Guarded: only override if the socket actually exists (1Password installed).
[ -S "$HOME/.1password/agent.sock" ] && SSH_AUTH_SOCK="$HOME/.1password/agent.sock" && export SSH_AUTH_SOCK

# --- Google Cloud CLI ---
# CLOUDSDK_* env OVERRIDES ~/.config/gcloud, so config lives here as code (that
# dir holds credentials and is .chezmoiignore'd). Opt out of usage reporting
# (also suppresses the first-run prompt).
export CLOUDSDK_CORE_DISABLE_USAGE_REPORTING=true
# macOS cask puts core binaries on PATH, but `gcloud components install` extras
# (e.g. gke-gcloud-auth-plugin) land in the SDK's own bin. Add when present;
# no-op on Linux (there components ship as separate OS packages).
[ -d /opt/homebrew/share/google-cloud-sdk/bin ] && \
  PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH" && export PATH

# --- Rootless Podman socket (Pop!_OS / Linux) ---
# Point Docker-expecting tools (Testcontainers, kind) at the rootless podman
# socket without running as root. Guarded on the socket, so it's a no-op on
# macOS (podman machine uses a different socket) and on boxes without podman.
# Also skipped when a real `docker` exists (Omarchy, Docker Desktop), so that
# enabling podman.socket never silently redirects the docker CLI to Podman.
if [ -S "${XDG_RUNTIME_DIR:-}/podman/podman.sock" ] && ! command -v docker >/dev/null 2>&1; then
  export DOCKER_HOST="unix://$XDG_RUNTIME_DIR/podman/podman.sock"
  export KIND_EXPERIMENTAL_PROVIDER=podman
fi

# --- Editor + tooling env ---
# Defaults only: keep an editor the session already chose. On Omarchy that is
# `omarchy-launch-editor`, which follows the editor picked in Omarchy's menu.
export EDITOR="${EDITOR:-nvim}"
export VISUAL="${VISUAL:-nvim}"
if [ -n "${OMARCHY_PATH:-}" ]; then
  # ansi follows the current Omarchy theme (Omarchy's bash setting, mirrored here
  # for zsh). BROWSER opens links from gh & co. detached from the terminal.
  export BAT_THEME=ansi
  export BROWSER="${BROWSER:-omarchy-launch-browser}"
else
  export BAT_THEME="TwoDark"
fi
export MANPAGER="sh -c 'col -bx | bat -l man -p'"
export MANROFFOPT="-c"
