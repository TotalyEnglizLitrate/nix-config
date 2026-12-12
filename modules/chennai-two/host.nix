# Chennai Two at https://chennai2.engliz.dev. The module lives in the Chennai Two repo
# (nix/module.nix, which documents its options) and comes in through the `chennai-two`
# tack pin:
#
#   [inputs.chennai-two]
#   url  = "gh:TotalyEnglizLitrate/chennai_two"
#   type = "fetch"
#
# The cert uses the same Cloudflare token as vaultwarden and jellyfin (engliz.dev zone,
# see secrets/agenix-rules.nix), and the record is orange-cloud with SSL mode
# "Full (strict)". Only Cloudflare can reach the site.
{
  config,
  inputs,
  lib,
  ...
}: let
  secretsDir = ../../secrets;
  has = name: builtins.pathExists (secretsDir + "/${name}.age");
in {
  assertions = [
    {
      assertion = has "cloudflare-dns-token";
      message = "secrets/cloudflare-dns-token.age is missing: run `agenix -e cloudflare-dns-token.age` in secrets/ and git add it";
    }
  ];

  imports = [
    ../nginx/host.nix
    "${inputs.chennai-two}/nix/module.nix"
  ];

  custom.chennaiTwo = {
    src = inputs.chennai-two;
    host = "chennai2.engliz.dev";
    acme = {
      email = config.cfg.user.email;
      cloudflareTokenFile = config.age.secrets.cloudflare-dns-token.path or "/run/agenix/cloudflare-dns-token";
    };
  };

  # same definition as modules/vaultwarden/host.nix; identical values merge fine
  age.secrets.cloudflare-dns-token = lib.mkIf (has "cloudflare-dns-token") {
    file = secretsDir + "/cloudflare-dns-token.age";
  };
}
