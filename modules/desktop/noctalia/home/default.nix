{
  lib,
  pkgs,
  config,
  ...
}: let
  sysmon = ["cpu_temp" "cpu_usage" "ram_used"];
  network = ["net_rx" "net_tx"];
  mkSysMonWidget = statList:
    builtins.listToAttrs (map (stat: {
        name = stat;
        value = {
          type = "sysmon";
          inherit stat;
          visualization = "none";
          scale = 0.85;
        };
      })
      statList);
  mkNetworkWidget = statList:
    builtins.listToAttrs (map (stat: {
        name = stat;
        value =
          (mkSysMonWidget [stat]).${stat}
          // {
            network_speed_compact = true;
          };
      })
      statList);
in {
  imports = [./theme.nix];

  programs.noctalia = {
    package = pkgs.noctalia;
    enable = true;
    settings = {
      theme = {
        mode = "dark";
        source = "custom";
        custom_palette = "stylix";
        templates = {
          enable_builtin_templates = false;
          enable_community_templates = false;
        };
      };

      shell = {
        setup_wizard_enabled = false;
        settings_show_advanced = true;
        settings_window_translucent = true;
        show_location = false;
        screen_time_enabled = true;
        animation.speed = 2.0;
        font_family = "0xProtoNerdFontPropo";
        panel = {
          transparency_mode = "glass";
          shadow = false;
          open_near_click_control_center = true;
          open_near_click_wallpaper = true;
        };
        launcher = {
          categories = false;
          providers.session.global = true;
          show_app_actions = true;
        };

        session.actions = [
          {
            action = "lock";
            shortcut = "1";
          }
          {
            action = "logout";
            shortcut = "2";
          }
          {
            action = "lock_and_suspend";
            shortcut = "3";
          }
          {
            action = "reboot";
            shortcut = "4";
          }
          {
            action = "shutdown";
            shortcut = "5";
            variant = "destructive";
          }
          {
            action = "command";
            shortcut = "6";
            command = "systemctl reboot --boot-loader-entry windows_Spyware.conf";
            glyph = "brand-windows";
            label = "Reboot to Windows";
          }
        ];

        greeter_sync = {
          auto_sync = true;
          privilege_command = "pkexec";
        };
        screenshot = {
          directory = "~/Pictures/Screenshots/";
        };

        password_style = "random";
        polkit_agent = true;
        popup_shadows = false;
      };

      plugins.enabled = [
        "nightwatch75/file-search"
        "blackbartblues/keymap"
        "noctalia/kaomoji"
        "icefish/phone-connect"
      ];

      osd.position = "top_right";

      bar = {
        order = ["main"];
        main = {
          background_opacity = 0.8;
          shadow = false;
          margin_ends = 0;
          margin_edge = 0;

          start = ["workspaces" "active_window"];
          center = ["group:center"];
          end =
            ["group:sysmon"]
            ++ ["group:network"]
            ++ ["group:tray"]
            ++ ["volume" "brightness" "privacy" "battery"];

          capsule_group = map (x:
            x
            // {
              opacity = 1.0;
              padding = 6.0;
              fill = "surface_container";
              enabled = true;
            }) [
            {
              id = "sysmon";
              members = sysmon;
              accordion = true;
            }
            {
              id = "network";
              members = network;
              accordion = true;
            }
            {
              id = "tray";
              members =
                [
                  "tray"
                  "icefish/phone-connect:bar"
                  "network"
                ]
                ++ lib.optional config.cfg.host.bluetooth "bluetooth";
            }
            {
              id = "center";
              members = ["notifications" "clock"];
            }
          ];
          thickness = 40;
          scale = 1.3;
          radius = 0;
        };
      };

      widget =
        {
          clock.format = "{:%a, %d %b} {:%H:%M}";
          battery.capsule = true;
          brightness.capsule = true;
          volume.capsule = true;
          active_window.capsule = true;
          privacy = {
            capsule = true;
            capsule_fill = "primary";

            active_color = "outline_variant";
            hide_inactive = true;
          };

          tray.drawer = true;
          network.show_label = false;
        }
        // (mkSysMonWidget sysmon) // (mkNetworkWidget network);

      lockscreen = {
        allow_empty_password = true;
        transition = ["disc" "zoom"];
        transition_duration = 750;
      };

      lockscreen_widgets = {
        enabled = true;
        schema_version = 2;
        widget_order = [
          "lockscreen-login-box"
          "lockscreen-widget-clock"
        ];

        grid = {
          cell_size = 16;
          major_interval = 4;
          visible = true;
        };

        widget = {
          "lockscreen-login-box" = {
            box_height = 64.0;
            box_width = 384.0;
            cx = 1128.0;
            cy = 1298.0;
            rotation = 0.0;
            type = "login_box";

            settings = {
              background_color = "surface_container";
              background_opacity = 0.88;
              background_radius = 12.0;
              input_opacity = 1.0;
              input_radius = 6.0;
              show_login_button = true;
            };
          };

          "lockscreen-widget-clock" = {
            box_height = 160.0;
            box_width = 432.0;
            cx = 1120.0;
            cy = 252.0;
            rotation = 0.0;
            type = "clock";

            settings = {
              center_text = true;
              format = "{:%a, %d %b}\\n{:%H:%M:%S}";
            };
          };
        };
      };
      control_center.calendar.show_event_cards = false;
      dock.enabled = false;
      audio = {
        enable_overdrive = true;
        enable_sounds = true;
      };
      brightness.minimum_brightness = 0.0;

      idle.behavior = {
        screen-off = {
          timeout = 90;
          action = "screen_off";
        };

        lock = {
          timeout = 300;
          action = "lock";
        };

        suspend = {
          timeout = 900;
          action = "lock_and_suspend";
        };
      };

      wallpaper = let
        wallpaperDir = "${config.home.homeDirectory}/Pictures/Wallpapers";
      in {
        automation.recursive = true;
        directory = wallpaperDir;
        default.path = "${wallpaperDir}/default.png";
      };
    };
  };
}
