#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

config='.#darwinConfigurations.tinoMac-mini.config.home-manager.users.tt'

nix flake metadata --json | jq -e '.locks.nodes | has("hermes-agent") | not' >/dev/null
nix flake metadata --json | jq -e '.locks.nodes | has("codex-app-list-fix-src") | not' >/dev/null
nix flake metadata --json | jq -e '.locks.nodes | has("agent-config")' >/dev/null

nix eval --json "$config.programs.zsh.enable" | jq -e '. == true' >/dev/null
nix eval --json "$config.programs.starship.enable" | jq -e '. == true' >/dev/null
nix eval --json "$config.programs.zsh.oh-my-zsh.enable" | jq -e '. == false' >/dev/null
nix eval --json "$config.programs.direnv.nix-direnv.enable" | jq -e '. == true' >/dev/null
nix eval --json "$config.programs.git.enable" | jq -e '. == true' >/dev/null
nix eval --json "$config.programs.git.settings.alias.clean-gone" | jq -e 'type == "string"' >/dev/null
nix eval --json "$config.programs.ssh.includes" | jq -e 'index("~/.ssh/1Password/config") and index("~/.ssh/config.local")' >/dev/null
nix eval --raw "$config.home.sessionVariables.SSH_AUTH_SOCK" | grep -Fqx '/Users/tt/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock'
nix eval --json "$config.launchd.agents" --apply 'agents: builtins.attrNames agents' |
  jq -e 'index("codex-cli-path") == null and index("codex-model-router") == null and index("iroh-ssh") != null and index("cliproxyapi") != null' >/dev/null
nix eval --json "$config.launchd.agents.cliproxyapi.config" |
  jq -e '
    .ProgramArguments[0:2] == ["/usr/bin/caffeinate", "-i"] and
    (.ProgramArguments[2] | startswith("/nix/store/")) and
    .ProgramArguments[3:] == ["-config", "/Users/tt/.cli-proxy-api/config.yaml", "-local-model"] and
    .KeepAlive == true and .RunAtLoad == true
  ' >/dev/null
nix eval --json "$config.programs.ssh.settings" --apply builtins.attrNames | jq -e 'index("bex-wsl") != null' >/dev/null
nix eval --json "$config.home.packages" --apply 'packages: map (package: package.name) packages' |
  jq -e '
    any(.[]; startswith("claude-code-")) and
    any(.[]; . == "claude-agent-acp-0.93.0") and
    any(.[]; . == "codex-0.179.0") and
    any(.[]; . == "codex-acp-2.3.0") and
    any(.[]; startswith("circleback-cli-")) and
    any(.[]; . == "cliproxyapi-8.1.36") and
    any(.[]; startswith("dcg-")) and
    all(.[]; startswith("opencodex-") | not) and
    all(.[]; startswith("codex-model-router-") | not) and
    any(.[]; startswith("gnupg-")) and
    any(.[]; startswith("pinentry-mac-")) and
    any(.[]; . == "ios-test") and
    any(.[]; startswith("simslim-")) and
    any(.[]; . == "simulator-launcher") and
    any(.[]; . == "t3-code-launcher") and
    all(.[];
      test("^(blueutil|bun|nodejs|pnpm|turso-cli|wrangler|vercel|mise|hermes-agent|tree|wget|xcodegen|fastlane|cmake|ninja)-")
      | not
    )
  ' >/dev/null

nix eval --json "$config.home.file" --apply 'files: builtins.attrNames files' |
  jq -e '
    all(.[]; endswith("/.config/karabiner/karabiner.json") | not) and
    any(.[]; endswith("/.config/aerospace/aerospace.toml")) and
    any(.[]; endswith("/.config/zed/settings.json")) and
    any(.[]; endswith("/.config/dcg/config.toml")) and
    any(.[]; endswith(".local/bin/dcg")) and
    any(.[]; endswith(".codex/keybindings.json")) and
    any(.[]; endswith(".codex/rules/default.rules")) and
    any(.[]; endswith(".codex/skills/use-1password-profile")) and
    any(.[]; endswith(".codex/skills/manage-project-environments")) and
    any(.[]; endswith(".codex/skills/turso-cli-cloudflare")) and
    any(.[]; endswith(".codex/skills/use-circleback-context")) and
    any(.[]; endswith(".claude/settings.json")) and
    any(.[]; endswith(".claude/skills/use-1password-profile")) and
    any(.[]; endswith(".claude/skills/manage-project-environments")) and
    any(.[]; endswith(".claude/skills/turso-cli-cloudflare")) and
    any(.[]; endswith(".claude/skills/use-circleback-context")) and
    all(.[]; endswith("/.p10k.zsh") | not) and
    all(.[]; endswith("/.wezterm.lua") | not)
  ' >/dev/null

# A recursive link would write through the skill's folder link into agent-config.
nix eval --json "$config.home.file" --apply 'files: [ files.".claude/skills/review-before-merge".recursive files.".codex/skills/review-before-merge".recursive ]' |
  jq -e '. == [false, false]' >/dev/null

nix eval --json "$config.home.activation.createCLIProxyDirectories" |
  jq -e '.after == ["writeBoundary"] and .before == ["setupLaunchAgents"]' >/dev/null
nix eval --json "$config.home.activation.prepareKarabinerConfig" |
  jq -e '.after == ["writeBoundary"] and .before == ["linkGeneration"]' >/dev/null

jq -e '
  .profiles[0].simple_modifications[0].from.key_code == "caps_lock" and
  .profiles[0].simple_modifications[0].to[0].key_code == "left_control" and
  ((.profiles[0].complex_modifications.rules | map(.manipulators | length) | add) == 6)
' config/karabiner.json >/dev/null
jq -e '.profiles[0].devices[0].identifiers == {"is_pointing_device": true, "product_id": 50495, "vendor_id": 1133}' config/karabiner.json >/dev/null
jq -e '
  [.profiles[0].complex_modifications.rules[].manipulators[]
    | select(.from.key_code == "3" or .from.key_code == "4")
    | .to[0].modifiers
    | index("left_control")]
  | length == 2 and all(.[]; . != null)
' config/karabiner.json >/dev/null
jq -e '.agent_servers."codex-acp".type == "registry" and .theme.mode == "system"' config/zed-settings.json >/dev/null

nix eval --raw '.#homeConfigurations."tt@linux-aarch64".activationPackage.drvPath' >/dev/null
nix eval --raw '.#homeConfigurations."tt@linux-x86_64".activationPackage.drvPath' >/dev/null

wsl='.#homeConfigurations."tizze@bex-wsl".config'
nix eval --json "$wsl.systemd.user.services" --apply 'services: builtins.attrNames services' |
  jq -e '. == ["bex-cache-maintenance", "iroh-ssh", "mac-nix-builder"]' >/dev/null
nix eval --json "$wsl.systemd.user.timers.bex-cache-maintenance.Timer" |
  jq -e '.OnCalendar == "hourly" and .Persistent' >/dev/null
nix eval --raw "$wsl.xdg.configFile.\"nix/machines\".text" | grep -Fq 'ssh-ng://tt@127.0.0.1:22440?'
nix eval --raw '.#homeConfigurations."tizze@bex-wsl".activationPackage.drvPath' >/dev/null
