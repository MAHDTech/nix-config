{ lib, ... }:
let
  upstreams = builtins.fromJSON (builtins.readFile ./upstreams.json);
in
{
  nix.settings = {
    substituters = map (cache: "https://${cache.host}") upstreams;
    extra-trusted-public-keys = map (cache: cache.publicKey) upstreams ++ [
      # Copied store paths can retain their original cache's signature.
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
    connect-timeout = lib.mkDefault 5;
  };
}
