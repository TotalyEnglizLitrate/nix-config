{
  pkgs,
  lib,
  config,
  inputs,
  ...
}: let
  c = config.lib.stylix.colors.withHashtag;
  themeName = "Stylix";

  theme = {
    base = "dark";
    colors = {
      window = c.base01;
      panel = c.base00;
      surface = c.base02;
      surface_hover = c.base03;
      surface_active = c.base04;
      outline = c.base03;
      text = c.base05;
      secondary = c.base04;
      dim = c.base04;
      accent = c.base0D;
      accent_hover = c.base0C;
      on_accent = c.base01;
      danger = c.base08;
      warning = c.base0A;
    };
  };

  # settings.json is rewritten by the app (window size, last chat, ...), so it
  # can't be a read-only store symlink. Merge only the declared keys instead.
  settings = {
    custom_theme = "${themeName}.json";
    check_for_updates = false;
    custom_titlebar = false;
    enter_sends = true;
    font = "system";
    notifications = true;
    theme = "system";
    zoom = 1.5;
  };
in {
  home.packages = [inputs.zapfast.packages.${pkgs.stdenv.hostPlatform.system}.default];

  xdg.configFile."zapfast/themes/${themeName}.json".text = builtins.toJSON theme;

  home.activation.zapfastSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
    f="${config.xdg.configHome}/zapfast/settings.json"
    mkdir -p "$(dirname "$f")"
    [ -f "$f" ] || echo '{}' > "$f"
    # drop the cached palette so zapfast regenerates it from the theme file
    ${pkgs.jq}/bin/jq '. * ${builtins.toJSON settings} | del(.custom_theme_cache)' "$f" > "$f.tmp" \
      && mv "$f.tmp" "$f"
  '';
}
