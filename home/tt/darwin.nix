{
  config,
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ../../modules/home/applications.nix
    ../../modules/home/bex-builder.nix
  ];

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
    homeDirectory = "/Users/${username}";
    # Keep Claude settings editable; changes remain visible in agent-config's Git diff.
    file.".claude/settings.json".source = lib.mkForce (
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/ghq/github.com/ttizze/agent-config/claude/settings.json"
    );
    packages = with pkgs; [
      ios-test
      pinentry_mac
      t3-code-launcher
    ];
    sessionVariables.SSH_AUTH_SOCK = "/Users/${username}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock";
  };

}
