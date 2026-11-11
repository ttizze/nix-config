{
  lib,
  nodejs_24,
  runCommand,
  writeShellApplication,
  executable ? "/Applications/T3 Code (Beta).app/Contents/MacOS/T3 Code (Beta)",
}:
let
  launcher = writeShellApplication {
    name = "t3-code";
    runtimeInputs = [ nodejs_24 ];
    text = ''
      unset ELECTRON_RUN_AS_NODE
      exec ${lib.escapeShellArg executable} "$@"
    '';
  };
in
runCommand "t3-code-launcher"
  {
    meta = {
      description = "Launch the installed T3 Code app with its own Node.js and npm runtime";
      mainProgram = "t3-code";
      platforms = lib.platforms.darwin;
    };
  }
  ''
    app="$out/Applications/T3 Code (Nix).app/Contents"
    mkdir -p "$out/bin" "$app/MacOS"
    ln -s ${launcher}/bin/t3-code "$out/bin/t3-code"
    ln -s ${launcher}/bin/t3-code "$app/MacOS/t3-code"
    cat > "$app/Info.plist" <<'PLIST'
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
      <dict>
        <key>CFBundleName</key><string>T3 Code (Nix)</string>
        <key>CFBundleDisplayName</key><string>T3 Code (Nix)</string>
        <key>CFBundleIdentifier</key><string>dev.tt.t3code-nix-launcher</string>
        <key>CFBundleExecutable</key><string>t3-code</string>
        <key>CFBundlePackageType</key><string>APPL</string>
        <key>CFBundleVersion</key><string>1</string>
      </dict>
    </plist>
    PLIST
  ''
