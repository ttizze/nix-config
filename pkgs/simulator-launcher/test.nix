{
  jq,
  runCommand,
  simulator-launcher,
  writeShellScriptBin,
}:
let
  # Every fake tool records its arguments, one "|" before each.
  probe = writeShellScriptBin "simslim" ''
    if [[ "$1" == list ]]; then
      printf '[
        {"udid":"PHONE","name":"iPhone","platform":"iOS","osVersion":"26.5","set":"default","state":"%s"},
        {"udid":"WATCH","name":"Watch","platform":"watchOS","osVersion":"26.5","set":"default","state":"Shutdown"},
        {"udid":"CLONE","name":"Clone 1 of iPhone","platform":"iOS","osVersion":"26.5","set":"testing","state":"Booted"},
        {"udid":"TEST","name":"ios-test-0123456789abcdef0123456789abcdef","platform":"iOS","osVersion":"26.5","set":"default","state":"Booted"}
      ]\n' "$DEVICE_STATE"
      exit
    fi
    { printf simslim; printf '|%s' "$@"; echo; } >> "$PROBE_LOG"
    exit "''${SLIM_STATUS:-0}"
  '';
  launcher = simulator-launcher.override { simslim = probe; };
  profile = ./development.json;
in
runCommand "simulator-launcher-check" { } ''
  mkdir -p tools
  cat > tools/osascript <<'SH'
  #!/bin/sh
  printf 'offer|%s\n' "$(printf '%s' "$4" | ${jq}/bin/jq -r 'map(.id + "=" + .label) | join(",")')" >> "$PROBE_LOG"
  printf '%s\n' "$DEVICE_CHOICE"
  SH
  cat > tools/xcode-select <<'SH'
  #!/bin/sh
  [ "$*" = -p ] && printf '%s\n' '/Xcode with spaces/Contents/Developer'
  SH
  cat > tools/open <<'SH'
  #!/bin/sh
  { printf open; printf '|%s' "$@"; echo; } >> "$PROBE_LOG"
  SH
  chmod +x tools/*
  offer='offer|PHONE=iPhone — iOS 26.5 — PHONE'
  slim='simslim|on|PHONE|--profile|${profile}'
  slimRunning='simslim|on|PHONE|--no-reboot|--profile|${profile}'
  open='open|-a|/Xcode with spaces/Contents/Applications/DeviceHub.app|devices://device/open?id=PHONE'
  # Finder provides only the tools that macOS ships.
  launch() {
    env -i PATH="$PWD/tools" PROBE_LOG="$PWD/calls" "$@"
  }
  expectCalls() {
    printf '%s\n' "$@" | diff - calls
    rm calls
  }

  launch DEVICE_STATE=Shutdown '${launcher}/bin/simulator' PHONE
  expectCalls "$slim" "$open"

  launch DEVICE_STATE=Booted DEVICE_CHOICE=PHONE \
    '${launcher}/Applications/Simulator (Slim).app/Contents/MacOS/simulator'
  expectCalls "$offer" "$slimRunning" "$open"

  launch DEVICE_STATE=Booted DEVICE_CHOICE= '${launcher}/bin/simulator'
  expectCalls "$offer"

  status=0
  launch DEVICE_STATE=Booted SLIM_STATUS=9 '${launcher}/bin/simulator' PHONE || status=$?
  test "$status" -eq 9
  expectCalls "$slimRunning"
  touch "$out"
''
