# nix-config

Reproducible configuration for `tt` on the Apple Silicon Macs `tinoMac-mini` and `tinoMacBook-Pro`, plus the shared interactive CLI environment used on Linux hosts. `just` selects a Mac's configuration by its local host name.

## Ownership

- Lix provides the Nix implementation.
- nix-darwin owns macOS system settings and declared native applications.
- Home Manager owns the stable user CLI and configuration files.
- Homebrew is used for declared macOS applications and the reviewed `blueutil` formula exception.
- Project runtimes and deployment tools belong to each project.
- Secrets remain in 1Password and are injected per process with `op run`.
- Stable Codex and Claude instructions and custom skills come from the pinned `ttizze/agent-config` flake.

Existing unmanaged applications are not removed automatically. Homebrew cleanup is intentionally `none`, and normal activation never upgrades casks.

Home Manager runs CLIProxyAPI on both Macs as `org.nix-community.home.cliproxyapi`
with the Nix-pinned executable and its embedded model catalog, and keeps the Mac
awake while it runs. Before the first activation on a Mac, create
`~/.cli-proxy-api/config.yaml` and unload any other CLIProxyAPI service: launchd
restarts this one until it can read the file and bind its port.

The private configuration and OAuth credentials stay in `~/.cli-proxy-api`,
outside the Nix store. An explicit `models.catalog` in that configuration
overrides the embedded catalog; omit it to follow the packaged model definitions.
Logs remain in `~/.local/state/cliproxyapi`. Reauthenticate Claude with
`cliproxyapi -config ~/.cli-proxy-api/config.yaml -claude-login`.

Home Manager initializes Karabiner from `config/karabiner.json` and migrates its old Nix-linked configuration to a writable file. Karabiner owns subsequent edits in `~/.config/karabiner/karabiner.json`, which Home Manager preserves during activation.

dcg inspects the shell commands that Claude Code and Codex run and stops the ones
that destroy data. Its policy is `config/dcg.toml`. When it stops ordinary work,
add the command to `tests/fixtures/dcg/allow.jsonl`, relax the rule named in the
denial, and run `bash tests/dcg.sh`.

Launch the installed `/Applications/T3 Code (Beta).app` through **T3 Code (Nix)**
in Home Manager Apps, or run `t3-code`. This launcher supplies Node.js and npm
only to T3 Code so its Device Hub installer can run. Quit an existing T3 Code
process before switching launchers. The app and its device tools retain their
own update mechanisms; Node.js is not added to the normal CLI environment.
If an update or direct launch starts T3 Code without this runtime, quit it and
open **T3 Code (Nix)** again.

Open **Simulator (Slim)** in Home Manager Apps, select a device, and click **起動**.
The same launcher is available as `simulator` (device picker) or `simulator <UDID>`.
Each launch boots and slims the selected device, then opens it in DeviceHub, which
replaced Apple's Simulator app in Xcode 27. It exits after opening and runs no
background watcher. If nothing opens, run `simulator` in a terminal to see the error.
Its [profile](pkgs/simulator-launcher/development.json) keeps app integrations,
pickers, widgets, Live Activities and accessibility available. Already-running
devices are slimmed without a reboot; services that a changed profile brings back
return at the next launch from shutdown. Run `simslim off <UDID>` to restore a stock
simulator.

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

## Xcode compilation cache

Swift and Clang builds across repositories share compiled results in
`~/Library/Developer/Xcode/DerivedData/CompilationCache.noindex`. Keep DerivedData
separate for each checkout. Xcode does this by default. Scripts that pass
`-derivedDataPath` can use a checkout-relative path such as `build/DerivedData`.
Prefix mappings let equivalent inputs match across worktrees, including Swift
packages. No project edits are required.

At login, the Home Manager `xcode-cache` agent sets the defaults for new apps
and exits. Relaunch Xcode after activation. The Nix wrappers also supply the
defaults to `xcodebuild` and `xcrun xcodebuild` in existing shells. A caller's
`XCODE_XCCONFIG_FILE` takes precedence over the workspace mapping file.
Pass `COMPILATION_CACHE_ENABLE_CACHING=NO` to `xcodebuild` to skip caching for
one build.

## Disposable iOS test destinations

On macOS, the Nix profile routes `xcodebuild test` and `test-without-building`
(including `xcrun xcodebuild`) through `ios-test`. Each explicit iOS Simulator
destination gets a disposable clone of the requested model and OS. A simulator ID
selects a model and runtime too. The shorthand `ios-test -scheme App` defaults
to iPhone 17 Pro.

The wrapper spaces independent simulator test commands 12 seconds apart.
The first starts immediately after setup. It records the last start in
`~/.local/state/ios-test/last-launch` and releases the lock before running
Xcode. Tests can overlap without a cap on concurrent runs. Xcode controls the exact
boot times and any additional workers within a single command.

When `-only-testing` selects only `TrainingAIUITests/TrainingAIUITests` or its
methods on a single simulator, the wrapper runs that class directly on its
disposable destination. It disables nested XCTest workers for that command.
Separate groups still run concurrently.

For those groups on iOS 18.5 or later, SimSlim 0.16.0 boots each disposable
device after the 12-second spacing check. Its [profile](pkgs/ios-test/simslim-training-ui.json)
disables only `com.apple.mediaanalysisd`, `com.apple.mediaanalysisd.service`,
`com.apple.PosterBoard` and `com.apple.chronod`. The wrapper removes the
device's overrides after deleting the clone. Older runtimes skip SimSlim.
Whole targets, mixed suites, multiple destinations and manual simulators
keep their existing settings.

On first use per model and iOS runtime, the wrapper boots a clean template in
the private device set at `~/.local/state/ios-test/Templates`. After boot, it
allows up to a minute for asset extraction to settle, then shuts the template
down. Concurrent first runs share this setup. Only the clones are passed to
Xcode. The wrapper rebuilds missing templates and detects changes to the
runtime build or the template's last boot time.

Each run deletes its own clones on exit. After a crash, the next run checks
unlocked records in `~/.local/state/ios-test` against the simulator inventory
before deleting leftovers. No background job runs. Existing devices, other
platforms and AgentDeviceRunner sessions stay separate.

For tests that require preinstalled data, set `IOS_TEST_ISOLATION=0` for that
invocation. Xcode's GUI, absolute Apple tool paths and shells without the Nix
profile on PATH bypass these wrappers.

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
