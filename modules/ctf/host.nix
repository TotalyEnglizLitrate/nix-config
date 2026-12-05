# EditaCTF behind nginx, TLS from a Cloudflare DNS-01 cert (same setup as vaultwarden).
# The Cloudflare record is orange-cloud (proxied); set SSL/TLS mode to "Full (strict)".
#
#   https://ctf.<domain>             terminal UI and CTFd (one origin)
#   wss://ctf.<domain>/pwn/<slug>    per-connection challenge containers
#
# The stack (nginx, CTFd, MariaDB, Redis, challenges) is the repo's own compose file,
# run by rootless podman as a dedicated user; the host nginx only forwards to it.
#
# To deploy, add the source as a tack pin (or set custom.ctf.src to a checkout):
#
#   [inputs.editactf]
#   url  = "gh:snuc-coding/EditaCTF_CLI?ref=ctfd-port"
#   type = "fetch"
#
# A local path copies the whole directory, ignored files such as .env included, into
# the world-readable nix store; point it only at a clean export.
#
# First deploy: CTFd gives admin to whoever completes /setup, so the public site never
# serves it. To run it,
#
#   custom.ctf.setup.enable = true;   # hosts/<host>/configuration.nix, then push
#
# which takes the public site down (503) and lets the stack's own nginx answer to
# localhost, so only someone who can forward the port gets in:
#
#   ssh -L 18081:127.0.0.1:18081 <host>     then open http://localhost:18081/setup
#
# Finish the form (choose teams mode), then flip it back.
#
# Container challenges live anywhere; each is a directory with a Dockerfile built
# FROM localhost/ctf-nsjail-base:
#
#   custom.ctf.challenges.ret2win = "${config.custom.ctf.src}/challenges/ret2win";
#
# and is reachable at wss://ctf.<domain>/pwn/ret2win.
#
# Secrets (see secrets/agenix-rules.nix):
#   cloudflare-dns-token.age   shared with vaultwarden: bare API token (Zone:DNS:Edit)
#   ctf-env.age                DB_PASSWORD=<openssl rand -hex 32>
#                              SECRET_KEY=<openssl rand -hex 32>
#
# Logs: journalctl -u editactf ; sudo -u editactf podman logs editactf_ctfd_1
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  cfg = config.custom.ctf;

  domain = "engliz.dev";
  siteHost = "ctf.${domain}";
  port = 18081; # the stack's nginx, bound locally only

  user = "editactf";
  uid = 2800; # fixed so the unit can name the user manager and runtime directory
  home = "/var/lib/${user}";

  secretsDir = ../../secrets;
  has = name: builtins.pathExists (secretsDir + "/${name}.age");

  envFile =
    if cfg.environmentFile != null
    then cfg.environmentFile
    else if has "ctf-env"
    then config.age.secrets.ctf-env.path
    else null;

  package = pkgs.callPackage "${cfg.src}/nix/package.nix" {};

  # https://www.cloudflare.com/ips/
  cloudflareRanges = [
    "173.245.48.0/20"
    "103.21.244.0/22"
    "103.22.200.0/22"
    "103.31.4.0/22"
    "141.101.64.0/18"
    "108.162.192.0/18"
    "190.93.240.0/20"
    "188.114.96.0/20"
    "197.234.240.0/22"
    "198.41.128.0/17"
    "162.158.0.0/15"
    "104.16.0.0/13"
    "104.24.0.0/14"
    "172.64.0.0/13"
    "131.0.72.0/22"
    "2400:cb00::/32"
    "2606:4700::/32"
    "2803:f800::/32"
    "2405:b500::/32"
    "2405:8100::/32"
    "2a06:98c0::/29"
    "2c0f:f248::/32"
  ];

  # Trust CF-Connecting-IP only from Cloudflare, then overwrite it with the result,
  # so the stack always receives an address the visitor could not choose.
  clientAddress = ''
    ${lib.concatMapStrings (range: "set_real_ip_from ${range};\n") cloudflareRanges}
    real_ip_header CF-Connecting-IP;
  '';
  forwardAddress = "proxy_set_header CF-Connecting-IP $remote_addr;\n";

  # The stack only listens on localhost, so its peer is always this host, seen as an
  # address on podman's private network.
  trustedProxies = pkgs.writeText "editactf-trusted-proxies.conf" ''
    set_real_ip_from 10.0.0.0/8;
    real_ip_header CF-Connecting-IP;
  '';

  challengeFile = pkgs.writeText "editactf-challenges.json" (builtins.toJSON {
    services = lib.mapAttrs' (slug: _:
      lib.nameValuePair "chal-${slug}" {
        image = "localhost/chal-${slug}";
        restart = "unless-stopped";
        read_only = true;
        cap_add = ["SYS_ADMIN"];
        security_opt = ["seccomp=unconfined" "unmask=/sys/fs/cgroup"];
        mem_limit = "4g";
        pids_limit = 1024;
        cpus = 2;
        networks = ["challenges"];
      })
    cfg.challenges;
  });

  compose = lib.concatStringsSep " " ([
      "podman-compose -p ${user}"
      "-f ${package}/infra/compose.yml"
    ]
    ++ lib.optional (cfg.challenges != {}) "-f ${home}/challenges.json");

  # in setup mode the stack also answers to the names a forwarded port is reached by
  stackHosts = [siteHost] ++ lib.optionals cfg.setup.enable ["localhost" "127.0.0.1"];

  start = pkgs.writeShellScript "editactf-start" ''
    set -eu
    podman build --build-arg WEBSOCAT_ARCH=${pkgs.stdenv.hostPlatform.uname.processor} \
      -t ctf-nsjail-base ${package}/infra/nsjail-base
    ${lib.concatStrings (lib.mapAttrsToList (slug: source: ''
        podman build -t localhost/chal-${slug} ${source}
      '')
      cfg.challenges)}
    # relative paths in compose files resolve against the first file's directory
    install -m 600 ${challengeFile} ${home}/challenges.json
    ${compose} up -d
  '';

  stop = pkgs.writeShellScript "editactf-stop" ''
    ${compose} down
  '';
in {
  imports = [../nginx/host.nix];

  options.custom.ctf = {
    src = lib.mkOption {
      type = lib.types.path;
      default = inputs.editactf or (throw "custom.ctf.src: add the editactf tack pin or set a path");
      defaultText = lib.literalExpression "inputs.editactf";
      description = "EditaCTF source tree";
    };
    challenges = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = {};
      description = "Container challenges: slug to build directory";
    };
    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "DB_PASSWORD and SECRET_KEY; defaults to the ctf-env age secret";
    };
    setup.enable = lib.mkEnableOption "first-run setup mode: the public site is closed and CTFd is reachable only through a forwarded port";
  };

  config = {
    assertions = [
      {
        assertion = has "cloudflare-dns-token";
        message = "secrets/cloudflare-dns-token.age is missing: run `agenix -e cloudflare-dns-token.age` in secrets/ and git add it";
      }
      {
        assertion = envFile != null;
        message = "secrets/ctf-env.age is missing: run `agenix -e ctf-env.age` in secrets/ (DB_PASSWORD=..., SECRET_KEY=...) and git add it";
      }
      {
        assertion = lib.all (slug: builtins.match "[a-z0-9-]+" slug != null) (lib.attrNames cfg.challenges);
        message = "custom.ctf.challenges: slugs may only contain a-z, 0-9 and '-'";
      }
    ];

    age.secrets = lib.mkMerge [
      # same definition as modules/vaultwarden/host.nix; identical values merge fine
      (lib.mkIf (has "cloudflare-dns-token") {
        cloudflare-dns-token.file = secretsDir + "/cloudflare-dns-token.age";
      })
      (lib.mkIf (has "ctf-env") {
        ctf-env.file = secretsDir + "/ctf-env.age";
      })
    ];

    virtualisation.podman.enable = true;

    users.groups.${user}.gid = uid;
    users.users.${user} = {
      isSystemUser = true;
      inherit uid home;
      group = user;
      createHome = true;
      # rootless podman: subordinate ids, and a user manager that runs without a login
      autoSubUidGidRange = true;
      linger = true;
      shell = pkgs.bashInteractive;
    };

    systemd.services.editactf = {
      description = "EditaCTF stack (rootless podman)";
      wantedBy = ["multi-user.target"];
      requires = ["user@${toString uid}.service"];
      after = ["user@${toString uid}.service" "network-online.target"];
      wants = ["network-online.target"];
      # newuidmap and newgidmap are setuid wrappers
      path = ["/run/wrappers" config.virtualisation.podman.package pkgs.podman-compose pkgs.coreutils];
      environment = {
        HOME = home;
        XDG_RUNTIME_DIR = "/run/user/${toString uid}";
        DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/${toString uid}/bus";
        SITE_HOST = lib.concatStringsSep " " stackHosts;
        HTTP_BIND = "127.0.0.1:${toString port}";
        SITE_DIR = "${package}/site";
        TRUSTED_PROXIES = "${trustedProxies}";
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = user;
        Group = user;
        WorkingDirectory = home;
        # read by systemd as root, so the secret needn't be readable by the user
        EnvironmentFile = lib.mkIf (envFile != null) envFile;
        ExecStart = start;
        ExecStop = stop;
        # the first start pulls images and compiles nsjail
        TimeoutStartSec = "30min";
        Restart = "on-failure";
        RestartSec = "30s";
      };
    };

    security.acme = {
      acceptTerms = true;
      defaults.email = config.cfg.user.email;
      certs.${siteHost} = {
        dnsResolver = "1.1.1.1:53";
        dnsProvider = "cloudflare";
        credentialFiles = lib.optionalAttrs (has "cloudflare-dns-token") {
          CLOUDFLARE_DNS_API_TOKEN_FILE = config.age.secrets.cloudflare-dns-token.path;
        };
        group = config.services.nginx.group;
      };
    };

    services.nginx.virtualHosts.${siteHost} = {
      useACMEHost = siteHost;
      forceSSL = true;
      extraConfig = ''
        ${clientAddress}
        # challenge file uploads from the CTFd admin panel
        client_max_body_size 100m;
      '';
      locations =
        if cfg.setup.enable
        # nothing is proxied: whoever completes /setup becomes admin
        then {"/".return = "503";}
        else {
          "/" = {
            proxyPass = "http://127.0.0.1:${toString port}";
            extraConfig = ''
              ${forwardAddress}
              proxy_buffering off;
            '';
          };
          # challenge websockets; the stack's nginx isolates them from the site
          "^~ /pwn/" = {
            proxyPass = "http://127.0.0.1:${toString port}";
            proxyWebsockets = true;
            extraConfig = ''
              ${forwardAddress}
              proxy_read_timeout 360s;
            '';
          };
          "^~ /setup".return = "403";
        };
    };
  };
}
