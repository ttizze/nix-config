{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "0.16.0";
in
stdenvNoCC.mkDerivation {
  pname = "simslim";
  inherit version;

  src = fetchurl {
    url = "https://github.com/MobAI-App/simslim/releases/download/v${version}/simslim-v${version}-macos-arm64.tar.gz";
    hash = "sha256-NiSuntn+IvmtdPUO8p037ZD36Z6vSbTJ5ix7GawNcq0=";
  };

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    install -Dm755 simslim $out/bin/simslim
    runHook postInstall
  '';

  meta = {
    description = "Disable the background services a simulator does not need";
    homepage = "https://github.com/MobAI-App/simslim";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
    mainProgram = "simslim";
  };
}
