{
  lib,
  fetchFromGitHub,
  rustPlatform,
}:
# The LocalSend receiver/sender that the 0rgl/localsend-plus Noctalia plugin runs as its daemon.
# The plugin refuses a controller older than the sources it ships, so bump rev when its panel says so.
rustPlatform.buildRustPackage {
  pname = "localsend-controller";
  version = "2.5.1";

  src = fetchFromGitHub {
    owner = "noctalia-dev";
    repo = "community-plugins";
    rev = "2aa247e8fcfee57e520048e02eca3e33dfebfe67";
    sparseCheckout = [ "localsend-plus/controller" ];
    hash = "sha256-KATHEKZ8IOq/9od/spTEboUHom8c9ucIQ3R4AZH68HU=";
  };
  sourceRoot = "source/localsend-plus/controller";

  cargoHash = "sha256-hLrfw03A13WFExJg7XS4hhg+YT8hzGh1+LlT1U8NOiA=";

  # The tests start several daemons that bind ports and multicast, which the build sandbox blocks.
  doCheck = false;

  meta = {
    description = "LocalSend daemon for the LocalSend Plus Noctalia plugin";
    homepage = "https://github.com/noctalia-dev/community-plugins/tree/main/localsend-plus";
    license = lib.licenses.mit;
    mainProgram = "localsend-controller";
  };
}
