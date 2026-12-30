{
  ios-test,
  jq,
  launcherApp,
  simslim,
  writeShellApplication,
}:
launcherApp {
  name = "simulator-launcher";
  appName = "Simulator (Slim)";
  identifier = "dev.tt.simulator-slim";
  description = "Select, slim and open an iOS simulator";
  command = writeShellApplication {
    name = "simulator";
    runtimeInputs = [
      jq
      simslim
    ];
    text = ''
      if (( $# > 1 )); then
        echo 'Usage: simulator [UDID]' >&2
        exit 2
      fi

      udid="''${1-}"
      if [[ -z "$udid" ]]; then
        # Xcode's testing set and the clones of ios-test belong to running tests.
        choices=$(simslim list --json | jq '[.[] | select(
          .platform == "iOS" and .set == "default" and (.name | startswith("${ios-test.clonePrefix}") | not)
        ) | {
          id: .udid,
          label: (.name + " — iOS " + .osVersion + " — " + .udid)
        }]')
        udid=$(osascript -l JavaScript ${./choose-device.js} "$choices")
        [[ -n "$udid" ]] || exit 0
      fi

      state=$(simslim list --json | jq -r --arg id "$udid" '.[] | select(.udid == $id) | .state')
      flags=()
      if [[ "$state" == Booted ]]; then
        flags+=(--no-reboot)
      fi
      simslim on "$udid" "''${flags[@]}" --profile ${./development.json}
      # DeviceHub replaced the Simulator app in Xcode 27 and takes the device as a link.
      developer_dir=$(xcode-select -p)
      exec open -a "''${developer_dir%/Developer}/Applications/DeviceHub.app" "devices://device/open?id=$udid"
    '';
  };
}
