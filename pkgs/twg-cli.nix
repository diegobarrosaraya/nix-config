# Atlassian TWG CLI (`twg`): Teamwork Graph and Cloud services from the shell.
# Upstream ships only a curl|bash installer; this pins the same binary it downloads.
# Bump: read DEFAULT_VERSION in https://teamwork-graph.atlassian.com/cli/install,
# then the hashes from https://teamwork-graph.atlassian.com/cli/SHA256SUMS-v<version>.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  installShellFiles,
}:
let
  version = "1.5.0";
  sources = {
    x86_64-linux = {
      os = "linux";
      arch = "x64";
      hash = "sha256-4+LI33PMj5TGow9kCsxmjn4KIB5a11zkuRUJhf4Rc74=";
    };
    aarch64-linux = {
      os = "linux";
      arch = "arm64";
      hash = "sha256-WIBg5cuuVrZY6a7s6gy1Opm91u3t+wiNM2kcSU0Emho=";
    };
    aarch64-darwin = {
      os = "darwin";
      arch = "arm64";
      hash = "sha256-LwimiyobS/m4JXJ8qxvNQmyzJJrR/NNop9w5fsFvG60=";
    };
  };
  src = sources.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "twg-cli";
  inherit version;

  src = fetchurl {
    url = "https://teamwork-graph.atlassian.com/cli/twg-${src.os}-${src.arch}-v${version}";
    inherit (src) hash;
  };

  dontUnpack = true;
  # Bun single-file executable: stripping drops the embedded JS payload.
  dontStrip = true;
  nativeBuildInputs = [ installShellFiles ] ++ lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  installPhase = ''
    install -Dm755 $src $out/bin/twg
  '';

  # Patch first so the binary runs in the sandbox (the hook would only run after this).
  # The bundled skills go to share/twg-skills for programs.ai-skills, so `twg setup`
  # never writes ~/.claude itself.
  dontAutoPatchelf = true;
  postFixup = ''
    ${lib.optionalString stdenv.hostPlatform.isLinux "autoPatchelf $out"}
    export HOME=$TMPDIR
    installShellCompletion --cmd twg \
      --bash <($out/bin/twg completion script bash) \
      --fish <($out/bin/twg completion script fish) \
      --zsh <($out/bin/twg completion script zsh)
    (cd $TMPDIR && $out/bin/twg skills install --local --yes >/dev/null)
    mkdir -p $out/share/twg-skills
    cp -rL $TMPDIR/.agents/skills/. $out/share/twg-skills/
    rm $out/share/twg-skills/*/.twg-install.json # holds sandbox paths
  '';

  meta = {
    description = "Atlassian Teamwork Graph CLI";
    homepage = "https://developer.atlassian.com/cloud/twg-cli/";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames sources;
    mainProgram = "twg";
  };
}
