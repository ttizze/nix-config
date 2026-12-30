{
  launcherApp,
  lib,
  nodejs_24,
  writeShellApplication,
  executable ? "/Applications/T3 Code (Beta).app/Contents/MacOS/T3 Code (Beta)",
}:
launcherApp {
  name = "t3-code-launcher";
  appName = "T3 Code (Nix)";
  identifier = "dev.tt.t3code-nix-launcher";
  description = "Launch the installed T3 Code app with its own Node.js and npm runtime";
  command = writeShellApplication {
    name = "t3-code";
    runtimeInputs = [ nodejs_24 ];
    text = ''
      unset ELECTRON_RUN_AS_NODE
      exec ${lib.escapeShellArg executable} "$@"
    '';
  };
}
