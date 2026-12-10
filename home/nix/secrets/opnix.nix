{ pkgs, ... }:
let
  secretGroup = if pkgs.stdenv.hostPlatform.isDarwin then "staff" else "users";
in
{
  programs.onepassword-secrets = {
    enable = true;
    secrets = {
      "sshPrivateKey" = {
        reference = "op://machines/SSH Key/private key";
        path = ".ssh/id_ed25519";
        mode = "0600";
        group = secretGroup;
      };
      "litellmMasterKey" = {
        reference = "op://machines/LiteLLM/master_key";
        path = ".config/litellm/master_key";
        mode = "0600";
        group = secretGroup;
      };
    };
  };
}
