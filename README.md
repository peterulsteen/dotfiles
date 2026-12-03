# dotfiles

My cross-platform CLI environment — one `git clone` away from a working setup on macOS, Pop!_OS, Arch (Omarchy), or Fedora. I manage it with [chezmoi](https://www.chezmoi.io) for the dotfiles, [mise](https://mise.jdx.dev) for tools and runtimes, and a thin OS-native package layer for the handful of things that genuinely need it.

I used to run this as a Nix/home-manager flake (it's still here, further down the git history). I bounced off it — I was spending more time fighting Nix than using my tools. This is the pragmatic replacement: boring, fast, and identical on every machine. My bar is **`git clone` → bootstrap → working in ~10 minutes** on a fresh box.

If you're just passing through: help yourself to anything useful. The ideas are more reusable than the specific tool choices, which are entirely my taste.

## Quickstart on a new machine

```sh
# 1. Install chezmoi (the only prerequisite)
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin

# 2. Initialize, fetch, and apply this repo
~/.local/bin/chezmoi init --apply peterulsteen/dotfiles

# 3. Set zsh as the login shell (macOS already ships /bin/zsh; Linux installs it
#    in the bootstrap, so run this after the first apply completes)
grep -qxF "$(command -v zsh)" /etc/shells || command -v zsh | sudo tee -a /etc/shells
chsh -s "$(command -v zsh)"
```

On first run chezmoi prompts me for a few per-machine values — name, email, SSH signing key (the 1Password public key, or blank to generate one), whether the machine is personal, and where my work repos live. They get written to `~/.config/chezmoi/chezmoi.toml` and never touch this repo.

> **Fresh macOS, first run:** the bootstrap installs Homebrew, which needs sudo to create `/opt/homebrew`, so it prompts for my password once — the script primes `sudo` before the (otherwise non-interactive) install to make that a clean prompt rather than a `Need sudo access on macOS` abort. Run `chezmoi init --apply` from a real terminal so it can ask. If you're somewhere it can't prompt (no TTY), run `sudo -v` first, or pre-install Homebrew (`/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"`) and then `chezmoi apply`.

From there chezmoi runs my bootstrap scripts on its own: it installs the OS-native package manager (or just its packages on Linux), then the self-managing tools (`mise`, `uv`, `rustup`, `claude`), then `mise install` to materialize every CLI and language runtime. `codex` comes in last via `npm install -g`, once mise has provided Node. If I left the signing key blank, a final step generates `~/.ssh/id_ed25519_signing` and uploads it to GitHub as a signing key with `gh ssh-key add`. That step also runs `gh auth login`, or adds the `admin:ssh_signing_key` scope to an existing login, when needed.

> One gotcha I hit: a fresh `mise install` pulls ~30 tools from GitHub releases and will blow through the unauthenticated API rate limit. The bootstrap now gets ahead of it: it installs `gh` first (one tool, a handful of API calls), logs in if it isn't already — asking for the `admin:ssh_signing_key` scope while it's there, so the signing-key step below needs no second browser trip — and exports `GITHUB_TOKEN` from `gh auth token` before the big install. If it can't (no TTY, or I skip the login) it falls back to warning me to set a token by hand. If a tool ever resolves to a bogus `vlatest` tag, that's the poisoned-cache symptom — `mise cache clear` and retry.

> A second one, macOS only: `eza` has no published macOS binaries, so mise builds it with `cargo`, which needs a *coherent* C toolchain. A company Mac handed to me had Command Line Tools 26.6 sitting next to the macOS 27.0 SDK, and the older `ld` couldn't parse the newer SDK's stub libraries — `error: unknown architecture arm64e.x1-macos` and `tapi error: malformed file`, on every C link, not just eza's. `softwareupdate --list` showed the matching CLT update; installing just that one (`sudo softwareupdate -i "Command Line Tools for Xcode 27.0-27.0"`, *not* the macOS upgrade also listed) fixed it. `ld -v` prints the linker version to compare against the newest SDK in `/Library/Developer/CommandLineTools/SDKs`.

## How I organize tools: the three-layer model

This is the decision I keep coming back to. Every tool lives in **exactly one** layer, chosen by who owns its *upgrades*:

| Layer | Who owns upgrades | What lives here | Why |
|---|---|---|---|
| **1. Self-managing** | The tool's own installer / `<tool> self update` | `mise`, `uv`, `rustup`, `claude`, `codex` | Things that ship fast and update themselves well. I bootstrap them once and leave them alone. |
| **2. mise** | `~/.config/mise/config.toml` | `node`, `go`, `terraform`, `opentofu`, `terragrunt`, `kubectl`, `helm`, `k9s`, `postgres`, `gh`, `lazygit`, `neovim`, `fzf`, `ripgrep`, `jq`, `fd`, `bat`, `eza`, `zoxide`, `atuin`, `starship`, `zellij`, `just`, `direnv`, `delta`, `carapace`, `gitleaks`, `stylua`, `selene`, `tree-sitter`, `turbo`, `shellcheck`, `actionlint`, `tealdeer`, `lua-language-server` | Cross-platform single-binary tools and language runtimes. One declarative file, same on all four OSs. |
| **3. Native pkg mgr** | `brew` / `apt` / `pacman` / `dnf` | `zsh` (login shell; built-in on macOS), `sheldon`, `ghostty`, `gnupg`, `docker-desktop` (macOS), `podman`, `podman-compose`, `stats` (macOS), `mosh`, `moshi-hook` (macOS; Moshi's installer on Linux), fonts, `coreutils`, `gnu-getopt`, `awscli`, `google-cloud-cli`, `pass`, `1password-cli` (personal machines only) | Things that need real OS integration: login shells, terminal emulators, system crypto, daemons, GUI apps, fonts. |

My one hard rule: **a tool gets exactly one layer.** No `claude` in both `~/.local/bin` and a Brewfile, no `node` in both mise and brew, no `rust` in mise (rustup owns it). When two layers fight over the same tool, I get silent drift — so I don't let them.

### Per-language runtimes

| Language | Manager | Notes |
|---|---|---|
| TypeScript / JavaScript | `mise` for Node; `corepack` for pnpm/yarn/npm | I let each repo's `package.json` `packageManager` field pin the package manager version. |
| Python | `uv` | Owns the interpreter, venvs, packages, and CLI tools — `uv tool install` replaces pipx for me. |
| Go | `mise` | |
| Rust | `rustup` | Per-project pinning via `rust-toolchain.toml`. |
| Lua | none | I use the LuaJIT bundled with Neovim and install the dev tools (stylua, selene, lua-language-server) through mise. |

## Shell

**zsh everywhere**, POSIX-clean. I ran fish for a while and liked it, but a login shell that can't parse a POSIX heredoc quietly breaks any GUI tool that spawns `$SHELL` and pipes it a script (an editor's "run this command", `cron`, an agent runner). zsh gives me the fish features I actually used without that tax:

- **Autosuggestions + syntax highlighting + fish-style abbreviations** via [sheldon](https://sheldon.cli.rs) (`dot_config/sheldon/plugins.toml`): `zsh-autosuggestions`, `fast-syntax-highlighting`, `zsh-completions`, and [`zsh-abbr`](https://github.com/olets/zsh-abbr). sheldon git-clones each plugin, so the set is byte-identical on every OS regardless of what brew/apt/pacman ship. The standalone niceties (starship, atuin, zoxide, direnv) are Layer-2 binaries, not plugins.
- **One environment file** — `dot_config/shell/env.sh` holds all env + PATH in strict POSIX and is sourced by both zsh (`dot_zprofile`) and bash (`dot_profile`/`dot_bashrc`), so the two never drift. It runs before `mise activate`, so mise's tool paths stay first (what `mise doctor` checks); machine-specific bits that don't belong in a public repo go in an unmanaged, `.chezmoiignore`d `~/.zshrc.local`, sourced at the same point.
- **Fast new tabs** — every `eval "$(tool init zsh)"` costs a process on every shell, so `dot_zshrc` caches those scripts (and sheldon's output) in `~/.cache/zsh`, regenerating each one only when the tool's binary changes. `mise activate` runs first so the tools resolve to their real binaries rather than mise shims. Starship uses the git CLI for `git_status`, and git keeps an untracked cache, so prompts stay quick in large repos.
- **Workstations vs. servers**: workstations get the full plugin stack; lean servers/VMs (chosen at `chezmoi init` via `isWorkstation`) get plain bash with just the shared env and a few aliases — no plugin manager to install on a box I SSH into once a month.
- **Machine-conditional bits are runtime-guarded, not templated** — the `docker`→`podman` shim and Pop!_OS GPU aliases key off `command -v`, so one config file stays correct on every machine without chezmoi `.tmpl` branches.

## Containers

On Linux I run **podman** — `podman compose` for compose files. My shell aliases `docker` → `podman` so the muscle memory still works, but it's a *guarded* alias, skipped when a real `docker` binary is present, so it never shadows the real thing.

On macOS I use **Docker Desktop** (`docker-desktop` cask), which provides the real `docker` CLI, so the guarded alias steps aside. `podman`/`podman-compose`/`podman-desktop` still install via the Brewfile for parity with the Linux machines, but the bootstrap does **not** auto-run `podman machine init`/`start` — if you want podman instead of Docker Desktop on a Mac, that's a manual step.

Switching a Mac that previously ran Dory: chezmoi won't uninstall it, so run `brew uninstall --cask dory && rm -rf ~/.dory` once.

## Menu-bar monitoring (Stats, macOS)

[Stats](https://github.com/exelban/stats) is the menu-bar system monitor. The app is a cask (Layer 3 — it's a GUI app), but its *config* needed a decision, because Stats keeps everything in `~/Library/Preferences/eu.exelban.Stats.plist` and that file resists being a dotfile in three ways:

- It's a **binary plist** — checking it in gives you an opaque blob in every `git diff`.
- **cfprefsd owns it, not the filesystem.** macOS caches preferences in memory and rewrites the file on its own schedule, so a plain `chezmoi apply` file-write gets clobbered on the next flush. A running Stats also writes its in-memory state back on quit.
- **A quarter of the keys are machine-specific**, and syncing them across two Macs is actively harmful: `NSWindow Frame …` encodes a display resolution (settings window lands off-screen on the other machine), `fan_0_speed` is a live RPM reading, `sensor_TaLP`/`sensor_TaRF` are raw Apple-Silicon SMC sensor IDs, and `remote_id` is a per-device UUID — which this public repo doesn't want.

So the plist is **not** checked in. Instead `run_onchange_after_45-stats-defaults.sh.tmpl` declares the portable 85-key subset as `defaults write` calls: which modules are on, each module's widget and colors, sensor selection, `temperature_units`, launch-at-login. It quits Stats, writes, and relaunches. The 26 machine-specific keys are left for Stats to own, and the script documents why each one is excluded so the list doesn't quietly grow back.

One trap worth writing down: `defaults read` prints booleans as `1`/`0`, so keys like `LaunchAtLoginNext` *look* like ints and aren't. The types in the script came from `plutil -convert xml1`, not `defaults read`. To re-derive the subset after changing settings in the GUI:

```sh
plutil -convert xml1 -o - ~/Library/Preferences/eu.exelban.Stats.plist
```

## Terminal sessions (Zellij)

I moved to [Zellij](https://zellij.dev) (Layer 2 / mise) after one too many reboots wiped out all my open terminals. It's configured for **session resurrection** so that stops happening:

- `config.kdl` is a *minimal override*, not a `clear-defaults` dump — I want upstream's default improvements to keep reaching me on upgrade.
- `session_serialization` + `serialize_pane_viewport` persist each session's tabs, panes, cwds, running commands, and on-screen scrollback. After a reboot, `zellij ls` shows the session as `EXITED`; I resurrect it from the session manager (`Ctrl+o` then `w`) and it rebuilds the layout and re-runs each pane's command.
- **Ghostty** opens a plain zsh; I start Zellij explicitly (`zellij attach main`, or `zj-restore` to resurrect from a backup). It *used* to auto-run `command = zellij attach --create main`, but auto-attaching to one fixed session made post-crash recovery awkward — a fresh window forced me back into whatever state `main` was in, with no easy path to a plain shell or a different session — so I dropped it.
- `layouts/claude.kdl` (`zellij --layout claude`) opens a Claude Code pane via `claude --continue`, so a resurrected session drops me back into the prior conversation, plus `edit` (nvim) and `shell` tabs.
- **Neovim ⇄ Zellij navigation:** `Ctrl+h/j/k/l` moves across both Neovim splits and Zellij panes, via [vim-zellij-navigator](https://github.com/hiasr/vim-zellij-navigator) on the Zellij side and [smart-splits.nvim](https://github.com/mrjones2014/smart-splits.nvim) on the Neovim side.
- **Crash-proofing the snapshot (belt to resurrection's suspenders).** Zellij keeps only *one* serialized snapshot per session and overwrites it every `serialization_interval` — so a crash mid-write, or a session that sheds tabs under memory pressure and then re-serializes the shrunken state, can destroy the only good copy. (Learned the hard way: a runaway Ghostty OOM clobbered a ~20-tab session down to 9.) Two guards close that hole: a launchd agent (`com.peterulsteen.zellij-layout-backup`) runs `~/.local/bin/zellij-layout-backup` every 3 min to tar the whole `session_info` tree into a rotating, off-cache dir (`~/.zellij-layout-backups`, content-hashed so idle minutes don't churn identical archives); and `zj-restore` fzf-picks an archive + session and relaunches that exact layout as a fresh session. A bad overwrite now costs at most a few minutes of tab structure, always recoverable from an earlier archive. macOS-only for now (the plist is `.chezmoiignore`d off Linux; a systemd user timer is the Linux TODO).

> **A privacy trade-off I made consciously:** `serialize_pane_viewport true` writes terminal *contents* to the local cache dir (`~/.cache/zellij` on Linux, `~/Library/Caches/org.Zellij-Contributors.Zellij` on macOS). It's local-only — never synced, never in this repo — but it's plaintext on disk, so I cap how much with `scrollback_lines_to_serialize`.

## Phone access (Moshi)

[Moshi](https://getmoshi.app) puts agent notifications, approvals, and a live Chat View of each session on my phone, through the `moshi-hook` daemon. `mosh` and `moshi-hook` come from the Brewfile on macOS (the `rjyo/moshi` formula is `brew trust`ed in step 10); on Linux `mosh` is in each `packages/*.txt` and `moshi-hook` comes from Moshi's own installer in step 20. Pairing (`moshi-hook pair`), `moshi-hook install`, and starting the service stay manual, since pairing needs a token from the phone. Mosh runs `mosh-server` over a non-interactive ssh, which never reads `.zprofile`, so `dot_zshenv` puts Homebrew's bin on PATH for exactly those shells. The daemon updates its own binary but never rewrites the agent hook configs it installed, so after an upgrade `moshi doctor` reports "hooks out of date" and Chat View can't open those sessions. A launchd agent (`com.peterulsteen.moshi-hooks-refresh`) closes the gap: it watches `/opt/homebrew/opt`, which Homebrew rewrites at the end of every upgrade, and re-runs `moshi install` whenever `moshi --version` changes (log: `~/Library/Logs/moshi-hooks-refresh.log`). Agents already running keep their old hooks until restarted. On Linux a systemd user path unit (`moshi-hooks-refresh.path`) does the same, watching `~/.local/bin`, where Moshi's installer and `moshi-hook update` put the binary. Either way it no-ops where moshi isn't installed or the host isn't paired yet.

## What's in this repo

```
.
├── README.md                                  this file
├── CLAUDE.md                                  notes for Claude Code working in this repo
├── .chezmoiignore                             per-OS + secret file exclusions (templated)
├── .github/workflows/gitleaks.yml             CI secret scan
├── Brewfile.darwin.tmpl                        macOS Homebrew formulas + casks
├── packages/
│   ├── arch.txt                               pacman package list (Arch + Omarchy)
│   ├── arch-aur.txt                           AUR-only packages (built with yay / makepkg)
│   ├── debian.txt                             apt package list (Pop!_OS, Ubuntu)
│   └── fedora.txt                             dnf package list
├── dot_zprofile / dot_zshrc                   zsh login env + interactive config
├── dot_zshenv.tmpl                            PATH for non-interactive ssh commands (mosh-server)
├── empty_dot_hushlogin                        macOS: skips login(1)'s "Last login" lookup on every new tab
├── dot_bashrc.tmpl / dot_profile              bash config for lean servers/VMs (Omarchy: layered on Omarchy's bash)
├── dot_local/bin/                             → ~/.local/bin/ (on PATH)
│   ├── zellij-layout-backup                   rotating off-cache backup of Zellij session layouts
│   ├── zj-restore                             fzf picker to resurrect a session from a backup archive
│   └── moshi-hooks-refresh                    re-runs `moshi install` after a moshi-hook upgrade
├── private_Library/private_LaunchAgents/      → ~/Library/LaunchAgents/ (macOS only, mode 0700)
│   ├── com.peterulsteen.zellij-layout-backup.plist.tmpl   runs the backup every 3 min
│   └── com.peterulsteen.moshi-hooks-refresh.plist.tmpl    runs the refresh on login + Homebrew relinks
├── run_onchange_after_50-reload-launchagents.sh.tmpl      (re)loads user LaunchAgents / enables systemd user units
├── dot_config/                                → ~/.config/
│   ├── shell/env.sh                           shared POSIX env + PATH (zsh + bash)
│   ├── sheldon/plugins.toml                   zsh plugin manifest (sheldon)
│   ├── zsh-abbr/user-abbreviations            fish-style abbreviations for zsh
│   ├── ghostty/modify_config                  terminal config (on Omarchy: adds a block to Omarchy's file)
│   ├── git/
│   │   ├── config.tmpl                        git config (per-machine email/signing + work includeIf)
│   │   ├── hooks/                             global gitleaks pre-commit hook
│   │   └── ignore                             global gitignore
│   ├── mise/config.local.toml.tmpl            mise tools manifest (→ ~/.config/mise/config.local.toml)
│   ├── nvim/                                  Neovim (LazyVim)
│   ├── starship.toml                          prompt config (not deployed on Omarchy, which ships its own)
│   ├── systemd/user/moshi-hooks-refresh.*     Linux: re-run `moshi install` after moshi-hook updates
│   └── zellij/                                multiplexer (config.kdl + layouts/)
├── run_onchange_before_10-install-package-managers.sh.tmpl   (re-runs when Brewfile/packages/*.txt change)
├── run_once_before_20-install-self-managers.sh.tmpl
├── run_onchange_30-mise-install.sh.tmpl
├── run_onchange_after_35-sheldon-plugins.sh.tmpl             (workstations only)
├── run_once_after_40-macos-defaults.sh.tmpl   (mac-only)
├── run_onchange_after_45-stats-defaults.sh.tmpl   Stats menu-bar prefs (mac-only)
└── run_once_after_60-ssh-signing-key.sh.tmpl      generate + upload a local signing key (blank signingkey only)
```

## Which machines this runs on

| OS | Package manager | How much I trust it |
|---|---|---|
| macOS (Apple Silicon, work-issued) | Homebrew | My daily driver — most exercised. |
| Pop!_OS (personal ThinkPad) | apt | My personal machine. |
| Omarchy / Arch | pacman (+ yay for AUR) | Personal Linux machine. On Omarchy the config layers on Omarchy's defaults instead of replacing them (see below). |
| Fedora | dnf | Same — supported, lightly used. |

I keep per-OS divergence small on purpose. The few differences are handled with chezmoi templates (`{{ if eq .chezmoi.os "darwin" }}`) and `.chezmoiignore` rules; the vast majority of the config and tooling is identical across all four.

## Omarchy

I like Omarchy's defaults, so on an Omarchy install the repo builds on them rather than replacing them:

- Ghostty, git and bash keep Omarchy's config (themes, font commands, aliases, Shift+Enter handling) and add mine on top.
- Neovim keeps Omarchy's theme plugins and remote clipboard; its lockfiles stay machine-local.
- No full `pacman -Syu` during bootstrap. Run `omarchy update` first, then `chezmoi init --apply`.
- Omarchy's Docker is used instead of Podman, and `google-cloud-cli` comes from the AUR via `yay`.
- After `chsh` to zsh, Omarchy's handy bash aliases and tmux layout helpers (`t`, `n`, `cx`, `tdl`, …) still work.

## Secrets

This repo is **public**, so nothing secret lives in it — no keys, tokens, or credentials. SSH keys, AWS configs, GnuPG keyrings, and 1Password vaults all live out-of-band. The per-machine bits that vary (signing key, personal vs. work email) come from values I'm prompted for at `chezmoi init`, stored in `~/.config/chezmoi/chezmoi.toml`, which is never committed.

My git identity is split by directory: commits default to my personal email, and an `includeIf "gitdir:…"` switches to my work email for repos under my work directory. One SSH signing key covers both, since GitHub verifies the signature against my account, not the commit email.

On personal Linux machines I use `1password-cli` as the secrets source. On the work-issued mac I manage secrets by hand, kept strictly separate from my personal accounts.

### Keeping secrets out (defense in depth)

I don't fully trust myself not to fat-finger a token into a commit, so there are four independent guards:

1. **Architecture** — per-machine secrets live outside the repo (above), and secret-bearing paths (`.ssh`, `.aws`, `.config/gh/hosts.yml`, `.netrc`, `.npmrc`, `.config/atuin`, `**/.env`, `**/*.key`, …) are in `.chezmoiignore` so `chezmoi add` refuses them.
2. **Pre-commit hook** — a global [gitleaks](https://github.com/gitleaks/gitleaks) hook (`dot_config/git/hooks/`, wired via `core.hooksPath`) scans staged changes on every commit, in every repo. gitleaks is itself a Layer-2 tool. Repos with their own `core.hooksPath` (Husky/lefthook) override it and are unaffected.
3. **GitHub push protection** — secret scanning + push protection are enabled on this repo (free for public repos). The server-side backstop if a local hook is ever skipped.
4. **CI** — `.github/workflows/gitleaks.yml` scans the full history on every push and PR.

If I ever bypass the hook with `git commit --no-verify`, that's on me — push protection is the last line. **If you fork this, enable push protection on your fork too.**

## How I update

```sh
chezmoi update                        # pull + apply latest dotfiles

mise self-update                      # self-managing tools
uv self update
rustup update
claude update
codex update

mise upgrade                          # mise-managed tools

brew upgrade                          # OS-native packages, per machine
sudo apt update && sudo apt upgrade
sudo pacman -Syu
sudo dnf upgrade
```

## If you want to fork this

It's MIT-licensed — go for it. A few starting points:

- Tool list lives in `dot_config/mise/config.local.toml.tmpl`.
- OS-native packages live in `Brewfile.darwin.tmpl` and `packages/*.txt`.
- The three-layer model is the part worth stealing; the specific tools are just mine.
- Enable push protection on your fork, and keep the gitleaks hook — a public dotfiles repo is an easy place to leak something.

## Credits

- chezmoi's [docs](https://www.chezmoi.io/quick-start/) and mise's [cookbook](https://mise.jdx.dev/configuration.html).
- The wider [dotfiles community](https://dotfiles.github.io/).

## License

MIT — see [`LICENSE`](LICENSE).
