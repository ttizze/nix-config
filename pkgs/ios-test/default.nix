{
  lib,
  python3,
  runCommand,
  runtimeShell,
  simslim,
  writeText,
  toolsDir ? "/usr/bin",
  startInterval ? 12,
}:
let
  # Xcode needs the disposable devices among the user's own; their names tell them apart.
  clonePrefix = "ios-test-";
  # Projects and Swift packages have different PROJECT_DIRs in the same checkout.
  cacheEnvironment = {
    COMPILATION_CACHE_ENABLE_CACHING_DEFAULT = "YES";
    CLANG_ENABLE_PREFIX_MAPPING = "YES";
    CLANG_ENABLE_PROJECT_PREFIX_MAPPING = "YES";
    SWIFT_ENABLE_PREFIX_MAPPING = "YES";
    SWIFT_ENABLE_PROJECT_PREFIX_MAPPING = "YES";
    XCODE_XCCONFIG_FILE = writeText "worktree.xcconfig" ''
      CLANG_OTHER_PREFIX_MAPPINGS = $(inherited) "$(WORKSPACE_DIR:dir:standardizepath)=/^wt"
      SWIFT_OTHER_PREFIX_MAPPINGS = $(inherited) "$(WORKSPACE_DIR:dir:standardizepath)=/^wt"
    '';
  };
in
runCommand "ios-test"
  {
    passthru = { inherit cacheEnvironment clonePrefix; };
    meta = {
      description = "Run iOS simulator tests on disposable destinations";
      mainProgram = "ios-test";
      platforms = [ "aarch64-darwin" ];
    };
  }
  ''
    mkdir -p "$out/bin"
    cat > "$out/bin/ios-test" <<'SH'
    #!${runtimeShell}
    tool="''${0##*/}"
    # Also cover terminals and agents started before the login environment changed.
    if [[ "$tool" != xcrun || " $* " == *" xcodebuild "* ]]; then
      ${lib.concatMapAttrsStringSep "\n  " (
        key: value: ''export ${key}="''${${key}-${value}}"''
      ) cacheEnvironment}
    fi
    # Keep the ordinary compiler, SDK lookup and build paths out of Python.
    if [[ "$tool" != ios-test && " $* " != *" test "* && " $* " != *" test-without-building "* ]]; then
      exec ${toolsDir}/"$tool" "$@"
    fi
    exec ${python3}/bin/python3 -IS ${./ios_test.py} ${toolsDir} ${toString startInterval} \
      ${simslim}/bin/simslim ${./simslim-training-ui.json} \
      ${clonePrefix} "$tool" "$@"
    SH
    chmod +x "$out/bin/ios-test"
    ln -s ios-test "$out/bin/xcodebuild"
    ln -s ios-test "$out/bin/xcrun"
  ''
