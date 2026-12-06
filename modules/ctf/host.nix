# EditaCTF at https://ctf.engliz.dev. The module itself lives in the EditaCTF repo
# (nix/module.nix, which documents its options and the first-deploy setup mode) and
# comes in through the `editactf` tack pin:
#
#   [inputs.editactf]
#   url  = "gh:snuc-coding/EditaCTF_CLI?ref=ctfd-port"
#   type = "fetch"
#
# This file only supplies what is specific to this host.
#
# Secrets (see secrets/agenix-rules.nix):
#   cloudflare-dns-token.age   shared with vaultwarden: bare API token (Zone:DNS:Edit)
#   ctf-env.age                DB_PASSWORD=<openssl rand -hex 32>
#                              SECRET_KEY=<openssl rand -hex 32>
#                              and, once custom.ctf.mail is enabled, one password per relay:
#                              RELAY_<NAME>_PASSWORD=<from the provider>   (see passwordEnv)
{
  config,
  inputs,
  ...
}: let
  secretsDir = ../../secrets;
in {
  imports = [
    ../nginx/host.nix
    "${inputs.editactf}/nix/module.nix"
  ];

  custom.ctf = {
    src = inputs.editactf;
    host = "ctf.engliz.dev";
    environmentFile = config.age.secrets.ctf-env.path;
    acme = {
      email = config.cfg.user.email;
      cloudflareTokenFile = config.age.secrets.cloudflare-dns-token.path;
    };

    # Outgoing mail through Resend (engliz.dev is a verified domain there). Add more
    # relays to the list for failover: the first usable one is used.
    mail = {
      enable = true;
      from = "ctf@engliz.dev";
      relays = [
        {
          name = "resend";
          host = "smtp.resend.com";
          security = "ssl"; # port 465
          username = "resend";
          passwordEnv = "RELAY_RESEND_PASSWORD"; # in ctf-env.age
          limits = {
            perDay = 100;
            perMonth = 3000;
          };
        }
      ];
    };
  };

  age.secrets = {
    # same definition as modules/vaultwarden/host.nix; identical values merge fine
    cloudflare-dns-token.file = secretsDir + "/cloudflare-dns-token.age";
    ctf-env.file = secretsDir + "/ctf-env.age";
  };
}
