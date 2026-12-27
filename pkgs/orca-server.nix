# Orca (stablyai/orca) headless server: `orca serve` without a desktop window.
# Prebuilt Node plus native helpers, so it is patched, not built.
# Bump: new tag at https://github.com/stablyai/orca/releases, then the sha256 of
# orca-server-linux-x64.tar.gz from orca-server-sha256sums.txt in the same release.
{ lib, stdenv, fetchurl, autoPatchelfHook }:
stdenv.mkDerivation rec {
  pname = "orca-server";
  version = "1.4.312";

  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-server-linux-x64.tar.gz";
    hash = "sha256-JOinz08RGVyHPfb0fLtUAkf8/zQccre13ejnt+uQSpQ=";
  };

  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];
  # Stripping can drop payload embedded in the bundled executables.
  dontStrip = true;

  installPhase = ''
    mkdir -p $out/lib $out/bin
    cp -r . $out/lib/orca-server
    # The launcher resolves its own symlink, so a link in bin/ finds the bundled Node.
    ln -s $out/lib/orca-server/bin/orca-ide $out/bin/orca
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
