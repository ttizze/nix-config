{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  # Linked in place, so edits apply at once and stay visible in agent-config's Git diff.
  agentConfig =
    path:
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/ghq/github.com/ttizze/agent-config/${path}";
  reviewSkill = lib.mkForce {
    source = agentConfig "skills/review-before-merge";
    # Replace a folder link made by hand; activation wrote through it into the repository.
    force = true;
  };
in
{
  imports = [
    ../../modules/home/applications.nix
    ../../modules/home/bex-builder.nix
  ];

  launchd.agents.cliproxyapi = {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/caffeinate"
        "-i"
        (lib.getExe pkgs.cliproxyapi)
        "-config"
        "${config.home.homeDirectory}/.cli-proxy-api/config.yaml"
        "-local-model"
      ];
      WorkingDirectory = "${config.home.homeDirectory}/.cli-proxy-api";
      KeepAlive = true;
      RunAtLoad = true;
      StandardOutPath = "${config.xdg.stateHome}/cliproxyapi/service.log";
      StandardErrorPath = "${config.xdg.stateHome}/cliproxyapi/service-error.log";
    };
  };

  # Xcode launched from the Dock does not inherit shell initialization.
  launchd.agents.xcode-cache = {
    enable = true;
    config = {
      RunAtLoad = true;
      ProgramArguments = [
        "/bin/sh"
        "-ec"
        (lib.concatMapAttrsStringSep "\n" (
          key: value: "/bin/launchctl setenv ${key} ${lib.escapeShellArg value}"
        ) pkgs.ios-test.cacheEnvironment)
      ];
    };
  };

  home = {
    activation.createCLIProxyDirectories =
      lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ]
        ''
          run install -d -m 700 -- ${lib.escapeShellArg "${config.home.homeDirectory}/.cli-proxy-api"} ${lib.escapeShellArg "${config.xdg.stateHome}/cliproxyapi"}
        '';
    homeDirectory = "/Users/${username}";
    file.".claude/settings.json".source = lib.mkForce (agentConfig "claude/settings.json");
    file.".claude/skills/review-before-merge" = reviewSkill;
    file.".codex/skills/review-before-merge" = reviewSkill;
    # Codex trusts its dcg hook at this path; changing the path would disable the hook until reviewed.
    file.".local/bin/dcg".source = lib.getExe pkgs.dcg;
    packages = with pkgs; [
      cliproxyapi
      ios-test
      pinentry_mac
      simslim
      simulator-launcher
      t3-code-launcher
    ];
    sessionVariables.SSH_AUTH_SOCK = "/Users/${username}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock";
  };

}
