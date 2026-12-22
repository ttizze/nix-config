{ config, lib, ... }:
{
  xdg.configFile = {
    "aerospace/aerospace.toml".source = ../../config/aerospace.toml;
    "zed/settings.json".source = ../../config/zed-settings.json;
  };

  # Karabiner requires a writable file. Migrate the old link before Home Manager removes it.
  home.activation.prepareKarabinerConfig = lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
    prepareKarabinerConfig() (
      target="$1"
      source="$2"
      oldLink=$(readlink -- "$target" || true)
      case "$oldLink" in
        /nix/store/*-home-manager-files/*/karabiner/karabiner.json)
          if [[ -f "$oldLink" ]]; then
            source="$oldLink"
          fi
          ;;
        "") [[ ! -e "$target" ]] || return 0 ;;
        *) return 0 ;;
      esac

      mkdir -p -m 700 -- "$(dirname -- "$target")"
      staged=$(mktemp -- "$target.XXXXXX")
      trap 'rm -f -- "$staged"' EXIT
      cat -- "$source" > "$staged"
      if [[ -n "$oldLink" && "$(readlink -- "$target")" == "$oldLink" ]]; then
        mv -fT -- "$staged" "$target"
      else
        mv --update=none -T -- "$staged" "$target"
      fi
    )
    run prepareKarabinerConfig ${lib.escapeShellArg "${config.xdg.configHome}/karabiner/karabiner.json"} ${../../config/karabiner.json}
  '';
}
