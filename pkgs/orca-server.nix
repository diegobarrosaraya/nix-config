# Orca (stablyai/orca) headless server: `orca serve` without a desktop window.
# Prebuilt Node plus native helpers, installed as shipped: NOT patched.
# Orca checks its bundled runtime: runtimes/node-<sha256>/bin/node must hash to the
# name of its directory, or every start fails with "The bundled runtime returned
# invalid readiness identity". autoPatchelfHook rewrites node, so the build after
# the 2026-12-27 nixpkgs bump crash-looped on cobalto. The binaries run through
# nix-ld instead (programs.nix-ld, asserted in ai-orca-server), as the first build did.
# Bump: new tag at https://github.com/stablyai/orca/releases, then the sha256 of
# orca-server-linux-x64.tar.gz from orca-server-sha256sums.txt in the same release.
{ lib, stdenv, fetchurl }:
stdenv.mkDerivation rec {
  pname = "orca-server";
  version = "1.4.312";

  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-server-linux-x64.tar.gz";
    hash = "sha256-JOinz08RGVyHPfb0fLtUAkf8/zQccre13ejnt+uQSpQ=";
  };

  # Stripping or patching changes the bundled binaries that Orca hashes.
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;

  installPhase = ''
    mkdir -p $out/lib $out/bin
    cp -r . $out/lib/orca-server
    # The launcher resolves its own symlink, so a link in bin/ finds the bundled Node.
    ln -s $out/lib/orca-server/bin/orca-ide $out/bin/orca
  '';

  # Fails the build if anything above changed a runtime Orca checks.
  doInstallCheck = true;
  installCheckPhase = ''
    found=0
    for d in $out/lib/orca-server/runtimes/node-*; do
      want=''${d##*/node-}
      got=$(sha256sum "$d/bin/node" | cut -d' ' -f1)
      [ "$got" = "$want" ] || { echo "orca-server: $d/bin/node hashes to $got, Orca expects $want" >&2; exit 1; }
      found=1
    done
    [ $found = 1 ] || { echo "orca-server: no bundled runtime found" >&2; exit 1; }
  '';

  meta = {
    description = "Orca runtime server (headless)";
    homepage = "https://github.com/stablyai/orca";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "orca";
  };
}
