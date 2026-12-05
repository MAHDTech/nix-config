{ lib, ... }:
let
  upstreams = builtins.fromJSON (builtins.readFile ./upstreams.json);
in
{
  imports = [ ./upstreams.nix ];

  nix.settings = {
    extra-substituters = map (
      cache: "https://nix-cache.slopageddon.app${cache.prefix}?priority=10"
    ) upstreams;
    hashed-mirrors = lib.mkDefault [
      "https://nix-cache.slopageddon.app/tarballs"
      "https://tarballs.nixos.org"
    ];
  };
  environment.variables.NIX_HASHED_MIRRORS = lib.mkDefault "https://nix-cache.slopageddon.app/tarballs https://tarballs.nixos.org";
}
