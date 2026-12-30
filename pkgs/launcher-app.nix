# Packages a command so that it also opens as a macOS app, for example from Spotlight.
{
  lib,
  runCommand,
  writeText,
}:
{
  name,
  appName,
  identifier,
  description,
  command,
}:
let
  executable = lib.getExe command;
  inherit (command.meta) mainProgram;
  infoPlist = writeText "${name}-Info.plist" (
    lib.generators.toPlist { escape = true; } {
      CFBundleName = appName;
      CFBundleDisplayName = appName;
      CFBundleIdentifier = identifier;
      CFBundleExecutable = mainProgram;
      CFBundlePackageType = "APPL";
      CFBundleVersion = "1";
    }
  );
in
runCommand name
  {
    meta = {
      inherit description mainProgram;
      platforms = lib.platforms.darwin;
    };
  }
  ''
    app="$out/Applications/${appName}.app/Contents"
    mkdir -p "$out/bin" "$app/MacOS"
    ln -s ${executable} "$out/bin/${mainProgram}"
    ln -s ${executable} "$app/MacOS/${mainProgram}"
    cp ${infoPlist} "$app/Info.plist"
  ''
