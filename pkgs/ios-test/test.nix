{
  ios-test,
  python3,
  runCommand,
}:
let
  tools = runCommand "fake-xcode-tools" { } ''
    mkdir -p "$out/bin"
    echo '#!${python3}/bin/python3 -IS' > "$out/bin/xcrun"
    cat ${./fake_xcode.py} >> "$out/bin/xcrun"
    chmod +x "$out/bin/xcrun"
    ln -s xcrun "$out/bin/xcodebuild"
    ln -s xcrun "$out/bin/simslim"
  '';
  package = ios-test.override {
    toolsDir = "${tools}/bin";
    simslim = "${tools}/bin/simslim";
    startInterval = 0.3;
  };
in
runCommand "ios-test-check" { } ''
  export HOME="$TMPDIR"
  ${python3}/bin/python3 -IS ${./test.py} ${package}/bin
  touch "$out"
''
