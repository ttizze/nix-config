{
  lib,
  stdenvNoCC,
  fetchurl,
  versionCheckHook,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "cliproxyapi";
  version = "8.1.36";

  src = fetchurl {
    url = "https://github.com/router-for-me/CLIProxyAPI/releases/download/v${finalAttrs.version}/CLIProxyAPI_${finalAttrs.version}_darwin_aarch64.tar.gz";
    sha256 = "b7fd03cba8790098cf9462dfab4dfd4c39cf4df56ad784d93a2967130f60775e";
  };

  sourceRoot = ".";
  dontBuild = true;
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 cli-proxy-api "$out/bin/cliproxyapi"
    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "-h";

  meta = {
    description = "Local API proxy for Claude, Codex, and other model providers";
    homepage = "https://github.com/router-for-me/CLIProxyAPI";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
    mainProgram = "cliproxyapi";
  };
})
