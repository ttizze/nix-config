# nix-config

Reproducible configuration for `tt` on the Apple Silicon Mac `tinoMac-mini`, plus the shared interactive CLI environment used on Linux hosts.

## Ownership

- Lix provides the Nix implementation.
- nix-darwin owns macOS system settings and declared native applications.
- Home Manager owns the stable user CLI and configuration files.
- Homebrew is used for declared macOS applications and the reviewed `blueutil` formula exception.
- Project runtimes and deployment tools belong to each project.
- Secrets remain in 1Password and are injected per process with `op run`.
- Stable Codex and Claude instructions and custom skills come from the pinned `ttizze/agent-config` flake.

Existing unmanaged applications are not removed automatically. Homebrew cleanup is intentionally `none`, and normal activation never upgrades casks.

Launch the installed `/Applications/T3 Code (Beta).app` through **T3 Code (Nix)**
in Home Manager Apps, or run `t3-code`. This launcher supplies Node.js and npm
only to T3 Code so its Device Hub installer can run. Quit an existing T3 Code
process before switching launchers. The app and its device tools retain their
own update mechanisms; Node.js is not added to the normal CLI environment.
If an update or direct launch starts T3 Code without this runtime, quit it and
open **T3 Code (Nix)** again.

## Commands

Enter the repository shell automatically with direnv, or explicitly:

```sh
nix develop
```

Then use the shared command interface:

```sh
just check
just build
just diff
just apply
just update nixpkgs
just rollback
```

`just apply` refuses the wrong host and a dirty Git worktree. It builds before requesting `sudo`. `just apps-update` is the only command that explicitly upgrades declared Homebrew casks.

## remote-agent build pair

The Mac sends remote-agent's Rust checks to the WSL PC as `ssh bex-wsl`, and the WSL PC's Nix builds `aarch64-darwin` on the Mac. Both links are SSH over `iroh-ssh` with the default n0 relays. `tizze@bex-wsl` is a Home Manager configuration that contains only this pair; the WSL PC's shell stays unmanaged.

`just apply` activates the Mac side. `just apply-bex-wsl` copies the committed source to the WSL PC, builds the activation there, and runs it as a user unit, because activation can restart the iroh-ssh server that carries the SSH session. The iroh and SSH private keys stay in `~/.local/state/bex-nix-builder` on each machine and are never part of the configuration.

## First activation

1. Install Lix with the multi-user installer.
2. Run `nix develop -c just check`.
3. Run `nix develop -c just build`.
4. Review `nix develop -c just diff`.
5. Commit the exact source being activated.
6. Run `nix develop -c just apply`.
7. Open a new shell and reboot before removing any legacy tool.

## Project environments

Initialize a project with one runtime template:

```sh
nix flake init -t github:ttizze/nix-config#bun
nix flake init -t github:ttizze/nix-config#node-pnpm
nix flake init -t github:ttizze/nix-config#python-uv
nix flake init -t github:ttizze/nix-config#ios
```

Cloudflare, Vercel, and Turso are additive recipes under `recipes/`; they are not separate runtime managers.

## Recovery

Run `just rollback` to select and activate the previous nix-darwin generation. If the interactive shell is broken, start `/bin/zsh -f`, source `/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh`, enter this repository, and run `nix develop -c just rollback`.

Homebrew application changes, authentication sessions, application databases, histories, and caches are outside Nix generation rollback and are never deleted by normal activation.

## Continuous integration

Checks run on standard GitHub-hosted runners. `macos-15` checks the repository
and project templates and builds the Darwin system without activation.
`ubuntu-24.04` and `ubuntu-24.04-arm` build the matching Linux Home Manager
configurations natively. Each runner installs Lix before using the pinned Nix
inputs.

The private `agent-config` input is fetched with the repository's existing
read-only deploy key. Fork pull requests do not receive that key or run jobs
that require it. Runner configuration and job scripts are checked by actionlint.

The experimental `codex-model-router` package and LaunchAgent have been removed.
