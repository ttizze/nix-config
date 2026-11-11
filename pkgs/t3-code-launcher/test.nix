{
  nodejs_24,
  runCommand,
  t3-code-launcher,
  writeShellScript,
}:
let
  probe = writeShellScript "t3-code-runtime-probe" ''
    set -euo pipefail
    test -z "''${ELECTRON_RUN_AS_NODE+x}"
    case ":$PATH:" in
      *:/usr/bin:/bin:*) ;;
      *) exit 1 ;;
    esac
    test "$(command -v node)" = '${nodejs_24}/bin/node'
    test "$(node --version)" = 'v${nodejs_24.version}'
    npm --version >/dev/null
    test "$#" -eq 2
    test "$1" = 'argument with spaces'
    test "$2" = '--literal=$HOME;false'
  '';
  launcher = t3-code-launcher.override { executable = probe; };
in
runCommand "t3-code-launcher-check" { } ''
  for executable in \
    '${launcher}/bin/t3-code' \
    '${launcher}/Applications/T3 Code (Nix).app/Contents/MacOS/t3-code'
  do
    env -i HOME="$TMPDIR" PATH=/usr/bin:/bin ELECTRON_RUN_AS_NODE=1 \
      "$executable" 'argument with spaces' '--literal=$HOME;false'
  done
  test ! -e '${launcher}/bin/node'
  test ! -e '${launcher}/bin/npm'
  test ! -e '${launcher}/bin/npx'
  touch "$out"
''
