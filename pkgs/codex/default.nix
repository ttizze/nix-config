{
  lib,
  stdenvNoCC,
  fetchurl,
  versionCheckHook,
}:
let
  releases = {
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      sha256 = "f5ddaf7d46079c0129c96a7f338aaa45720dc01ff0c27354c211e7beeecc9333";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      sha256 = "2e03124a73bd05e332fca1d82beccdcdc05890ec3629fba919aa4044bec7d179";
    };
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      sha256 = "415bdd1152999b6d54c36986fb8f0b6fcf0ed6dfd1fdeab6f3137273cf1eb3cf";
    };
  };
  release = releases.${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "codex";
  version = "0.179.0";

  src = fetchurl {
    url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-${release.target}.tar.gz";
    inherit (release) sha256;
  };

  sourceRoot = ".";
  dontBuild = true;
  # Preserve the complete upstream layout, signed binaries, and companion hashes.
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -R bin codex-package.json codex-path codex-resources "$out/"
    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  meta = {
    description = "OpenAI coding agent with its upstream runtime companions";
    homepage = "https://github.com/openai/codex";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames releases;
    mainProgram = "codex";
  };
})
