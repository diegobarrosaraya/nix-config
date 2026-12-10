{ ... }:
{
  flake.modules.homeManager.desktop-umbriel =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
      umbrielBin = lib.getExe' inputs.umbriel.packages.${system}.default "umbriel";
      # umbriel-launch-or-focus APP_ID CMD...: focus the first window with that app id, else spawn CMD.
      launchOrFocus = pkgs.writeShellScriptBin "umbriel-launch-or-focus" ''
        app="$1"; shift
        id=$(${umbrielBin} windows --json | ${lib.getExe pkgs.jq} -r --arg a "$app" 'map(select(.app_id == $a))[0].id // empty')
        if [ -n "$id" ]; then exec ${umbrielBin} msg window-focus "$id"; fi
        exec ${umbrielBin} msg spawn "$*"
      '';
      # Umbriel's `settings` replaces its packaged config, so start from the upstream example
      # (every default keybind and window rule) and override only what differs.
      upstream = builtins.fromTOML (builtins.readFile "${inputs.umbriel}/examples/config.toml");
    in
    {
      # The packaged launchers ship an icon the YAMIS pack cannot theme (a store-path PNG for Prisma,
      # an app-only name for ZenNotes), so point them at generic YAMIS icons.
      xdg.desktopEntries = {
        "dev.noctalia.luciole" = {
          name = "Luciole";
          genericName = "File Manager";
          comment = "Browse and manage files";
          exec = "luciole %F";
          icon = "system-file-manager";
          categories = [ "System" "FileTools" "FileManager" ];
          mimeType = [ "inode/directory" ];
          startupNotify = true;
          settings.StartupWMClass = "dev.noctalia.luciole";
        };
        "dev.noctalia.luciole-chooser" = {
          name = "Luciole File Chooser";
          exec = "luciole --file-chooser-service";
          icon = "system-file-manager";
          noDisplay = true;
        };
        bottom = {
          name = "bottom";
          genericName = "System Monitor";
          comment = "A customizable cross-platform graphical process/system monitor for the terminal.";
          exec = "btm";
          icon = "utilities-system-monitor";
          terminal = true;
          categories = [ "System" "ConsoleOnly" "Monitor" ];
        };
        syncthing-ui = {
          name = "Syncthing Web UI";
          genericName = "File synchronization UI";
          comment = "Opens Syncthing's Web UI in the default browser (Syncthing must already be started).";
          exec = "syncthing browser";
          icon = "syncthingtray";
          categories = [ "Network" "FileTransfer" "P2P" ];
        };
        prisma-access-browser = {
          name = "Prisma Access Browser";
          comment = "Palo Alto Prisma Access Browser";
          exec = "prisma-access-browser --no-sandbox %U";
          icon = "chromium";
          categories = [ "Network" "WebBrowser" ];
          mimeType = [ "text/html" "text/xml" "application/xhtml+xml" "x-scheme-handler/http" "x-scheme-handler/https" ];
        };
        zennotes-desktop = {
          name = "ZenNotes";
          comment = "Keyboard-first local Markdown notes";
          exec = "zennotes-desktop %U";
          icon = "gnote";
          categories = [ "Office" "Utility" "TextEditor" ];
          mimeType = [ "text/markdown" "x-scheme-handler/zennotes" ];
          settings.StartupWMClass = "ZenNotes";
        };
      };
      imports = [
        inputs.umbriel.homeModules.default
        inputs.noctalia.homeModules.default
        inputs.luciole.homeModules.default
      ];

      programs.umbriel = {
        enable = true;
        package = inputs.umbriel.packages.${system}.default;
        settings = lib.recursiveUpdate upstream {
          general.autostart = [ "noctalia" ];
          input.keyboard = {
            layout = "us,es";
            options = "caps:ctrl_modifier,grp:alt_space_toggle";
          };
          layout.mode = "dwindle";
          # Lists replace upstream's, so append to keep its window rules.
          workspace = [ { name = "ZOOM"; } ];
          window_rule = upstream.window_rule ++ [
            # Zoom runs through Xwayland (turning that off makes it very slow). Its screen
            # share goes through xdg-desktop-portal-umbriel: pick "PipeWire" in Zoom's
            # share settings. Verify app_id and titles with `umbriel windows --json`.
            {
              match.app_id = "^zoom$";
              default_workspace = "ZOOM";
            }
            # Zoom reuses windows and retitles them after they open, and placement keys apply once.
            # A blanket float with a tile exception for the main titles therefore tiled the
            # notification. Float only known popup titles instead; main windows tile by default.
            # Titles come from community sway/i3 configs (madic-creates/Sway-DE, edran and jonschoning
            # dotfiles) and from this machine's `umbriel windows --json`. Not confirmed against Zoom docs.
            # Sway re-runs for_window on every title change; Umbriel does not, so no float-all-then-tile.
            {
              match.app_id = "^zoom$";
              match.title = "^(zoom|Choose ONE of the audio conference options|zoom_linux_float_message_reminder|zoom_linux_float_video_window|as_toolbar|ZPToolBarParentWin|Settings|Zoom|Chat|Participants|Reactions|menu window)$";
              default_floating = true;
            }
          ];
          keybinds."Mod+Z" = {
            action = "workspace-switch ZOOM";
            repeat = false;
          };
          keybinds."Mod+Return" = {
            action = "spawn alacritty";
            repeat = false;
          };
          keybinds."Mod+Alt+L" = {
            action = "workspace-set-layout toggle";
            repeat = false;
          };
          # Vertical wheel changes workspace, horizontal wheel moves between windows.
          # Upstream bound Mod+WheelUp/Down to window focus.
          keybinds."Mod+WheelUp" = {
            action = "workspace-previous";
            cooldown_ms = 150;
          };
          keybinds."Mod+WheelDown" = {
            action = "workspace-next";
            cooldown_ms = 150;
          };
          keybinds."Mod+WheelLeft" = {
            action = "window-focus-left";
            cooldown_ms = 150;
          };
          keybinds."Mod+WheelRight" = {
            action = "window-focus-right";
            cooldown_ms = 150;
          };
          keybinds."Mod+Shift+S" = {
            action = "spawn noctalia msg screenshot-annotate";
            repeat = false;
          };
          # Upstream already binds Mod+M (maximize to edges), Mod+Ctrl+F (maximize),
          # Mod+T (floating) and Mod+P (pin). These fill the gaps.
          # Replaces upstream's Mod+M (maximize to edges).
          keybinds."Mod+M" = {
            action = "window-toggle-maximize";
            repeat = false;
          };
          # Replaces upstream's Mod+F (fullscreen): maximize without edges. Fullscreen moves to Mod+Shift+F.
          keybinds."Mod+F" = {
            action = "window-toggle-maximize";
            repeat = false;
          };
          keybinds."Mod+Shift+F" = {
            action = "window-toggle-fullscreen";
            repeat = false;
          };
          # Replaces upstream's Mod+Ctrl+F (maximize).
          keybinds."Mod+Ctrl+F" = {
            action = "window-toggle-maximize-to-edges";
            repeat = false;
          };
          # Sway's Mod4+Shift+space. Replaces upstream's move-to-scratchpad on this key.
          keybinds."Mod+Shift+Space" = {
            action = "window-toggle-floating";
            repeat = false;
          };
          # Sway's Mod4+Shift+minus. Showing stays on upstream's Mod+Tab (scratchpad-focus-next),
          # because upstream uses Mod+Minus to shrink the column.
          keybinds."Mod+Shift+Minus" = {
            action = "window-move-to-scratchpad";
            repeat = false;
          };
          keybinds."Mod+N" = {
            action = "window-minimize";
            repeat = false;
          };
          keybinds."Mod+Shift+N" = {
            action = "window-restore-minimized";
            repeat = false;
          };
          # Same command as Sway's Mod+A, but focus the existing "agents" window when there is one.
          keybinds."Mod+A" = {
            action = "spawn umbriel-launch-or-focus zellij-agents alacritty --class zellij-agents -e zellij attach --create agents";
            repeat = false;
          };
          # Replaces window-center on Mod+C.
          keybinds."Mod+C" = {
            action = "spawn noctalia msg panel-toggle control-center";
            repeat = false;
          };
          keybinds."Mod+V" = {
            action = "spawn noctalia msg panel-toggle clipboard";
            repeat = false;
          };
          keybinds."Mod+Shift+E" = {
            action = "spawn noctalia msg panel-toggle session";
            repeat = false;
          };
          # Replaces upstream's Mod+Escape session-quit.
          keybinds."Mod+Escape" = {
            action = "spawn noctalia msg session lock";
            repeat = false;
          };
          # Swap the active workspace's windows with the neighbouring monitor.
          keybinds."Mod+Ctrl+Left" = {
            action = "workspace-swap-active-output-left";
            repeat = false;
          };
          keybinds."Mod+Ctrl+Right" = {
            action = "workspace-swap-active-output-right";
            repeat = false;
          };
          # Move only the focused window to the neighbouring monitor.
          keybinds."Mod+Ctrl+Shift+Left" = {
            action = "window-move-to-output-left";
            repeat = false;
          };
          keybinds."Mod+Ctrl+Shift+Right" = {
            action = "window-move-to-output-right";
            repeat = false;
          };
          # Replaces upstream's Mod+Space scratchpad-toggle.
          keybinds."Mod+Space" = {
            action = "spawn noctalia msg panel-toggle launcher";
            repeat = false;
          };
        };
      };

      # bitwarden-cli: the Noctalia Bitwarden plugin runs `bw serve` (Vaultwarden on cobalto).
      home.packages = [
        launchOrFocus
        pkgs.zoom-us
        pkgs.bitwarden-cli
        # gtk.enable is false, so gtk.iconTheme would install nothing. The name is set through dconf below.
        config.stylix.icons.package
      ];

      # Declarative base in ~/.config/noctalia/config.toml. Changes made in the Settings GUI land in
      # ~/.local/state/noctalia/settings.toml and win over this file; Noctalia drops a key there once it
      # matches this file, so delete that file to reset to what is declared here.
      # Not declared (runtime or private): wallpaper paths, calendar account, location.
      programs.noctalia = {
        enable = true;
        package = inputs.noctalia.packages.${system}.default;
        # widgets.toml: desktop and lockscreen widget layouts (positions per output), copied from the GUI state.
        settings = lib.recursiveUpdate (builtins.fromTOML (builtins.readFile ./widgets.toml)) {
          plugins = {
            # Ids come from each plugin's plugin.toml, not from its directory name.
            enabled = [
              "noctalia/world_clock"
              "noctalia/bitwarden"
              "noctalia/notes"
              "noctalia/umbriel-companion"
              "noctalia/screen_recorder"
              "prponkshe/umbriel-displays"
              "levi/warp" # drives warp-cli/warp-svc from network-cloudflare-warp
              "felipeartur/ai-usagebar" # CLI comes from ai-tools.nix
              "avivbintangaringga/nix-monitor"
              "rylos/syncthing"
              "noctalia/wallhaven"
            ];
            # An explicit list replaces the default git sources. Path sources are never updated by Noctalia.
            source = [
              {
                name = "official";
                kind = "path";
                location = "${inputs.noctalia-plugins}";
                enabled = true;
              }
              {
                name = "community";
                kind = "git";
                location = "https://github.com/noctalia-dev/community-plugins";
                enabled = true;
              }
            ];
          };

          plugin_settings = {
            "felipeartur/ai-usagebar" = {
              panel_placement = "floating";
              panel_position = "center";
              show_priorities = true;
            };
            "levi/warp" = {
              panel_placement = "floating";
              panel_position = "center";
            };
            "noctalia/notes" = {
              notes_dir = "${config.home.homeDirectory}/Notes/quick";
              panel_position = "center";
            };
            "noctalia/umbriel-companion" = {
              panel_placement = "floating";
              panel_position = "center";
            };
          };

          bar = {
            order = [ "top" ];
            top = {
              enabled = true;
              position = "right";
              thickness = 50;
              scale = 1.5;
              margin_edge = 8;
              margin_ends = 8;
              widget_spacing = 16;
              start = [
                "workspaces"
                "group:g2"
              ];
              center = [ ];
              end = [
                "bar"
                "bar_2"
                "group:g1"
                "volume"
                "network"
                "bluetooth"
                "battery"
                "clock"
              ];
              monitor."eDP-1".position = "left";
              capsule_group = [
                {
                  id = "g1";
                  accordion = true;
                  accordion_direction = "end";
                  border_width = 1.0;
                  enabled = true;
                  fill = "surface_container";
                  opacity = 1.0;
                  padding = 6.0;
                  members = [
                    "notifications"
                    "session"
                    "tray"
                    "warp"
                    "recorder"
                    "clipboard"
                    "brightness"
                    "notes"
                  ];
                }
                {
                  id = "g2";
                  accordion = false;
                  accordion_direction = "end";
                  border_width = 1.0;
                  enabled = true;
                  fill = "surface_container";
                  opacity = 1.0;
                  padding = 6.0;
                  members = [
                    "audio_visualizer"
                    "media"
                  ];
                }
              ];
            };
          };

          widget = {
            bar.type = "noctalia/umbriel-companion:bar";
            bar_2.type = "felipeartur/ai-usagebar:bar";
            warp.type = "levi/warp:warp";
            notes.type = "noctalia/notes:notes";
            recorder.type = "noctalia/screen_recorder:recorder";
            battery.show_label = false;
            bluetooth = {
              glyph_position = "after";
              show_label = true;
            };
            brightness.show_label = false;
            network.show_label = false;
            volume.show_label = false;
            taskbar = {
              item_spacing = 16;
              pinned = [
                "helium"
                "zen"
              ];
              prefer_symbolic_icons = true;
            };
            workspaces = {
              capsule_fill = "on_tertiary";
              pill_scale = 0.7;
              show_labels = false;
            };
          };

          dock = {
            background_opacity = 1.0;
            concave_edge_corners = false;
            launcher_position = "start";
            margin_edge = 5;
            pinned = [
              "zen"
              "helium"
            ];
            position = "right";
            reserve_space = false;
            show_dots = true;
            smart_auto_hide = true;
          };

          control_center = {
            width = 870;
            calendar.show_week_numbers = true;
          };

          lockscreen = {
            blur_intensity = 0.0;
            transition = [ "wipe" ];
            transition_duration = 1400;
          };

          hot_corners = {
            enabled = true;
            top_left.action = "window_switcher";
          };

          osd = {
            background_opacity = 1.0;
            position = "center";
            position_vertical = "center";
          };

          shell = {
            app_icon_color = "on_error_container";
            avatar_path = "${config.home.homeDirectory}/Pictures/Photos/me.jpeg";
            font_family = "Jost*";
            umbriel_audio_provider_enabled = true;
            umbriel_overview_type_to_launch_enabled = true;
            greeter_sync.auto_sync = true;
            launcher = {
              search_position = "top";
              panels.ignored = [
                "polkit"
                "test"
                "launcher"
                "noctalia/notes:panel"
                "noctalia/bitwarden:fields"
                "noctalia/umbriel-companion:panel"
                "prponkshe/umbriel-displays:panel"
              ];
              providers.panels.global = false;
            };
            panel = {
              control_center_placement = "floating";
              control_center_position = "center";
              session_placement = "floating";
              session_position = "center";
              wallpaper_placement = "floating";
            };
            screen_corners.enabled = true;
            screenshot.annotate = true;
            session.grid = true;
          };

          theme = {
            mode = "dark";
            source = "community";
            builtin = "Ayu";
            custom_palette = "grok";
            wallpaper_scheme = "m3-monochrome";
            templates.builtin_ids = [
              "alacritty"
              "gtk3"
              "gtk4"
              "helix"
              "luciole"
              "qt"
              "umbriel"
            ];
          };
        };
      };

      # The Stylix gtk target is off here (Noctalia owns gtk.css), so it never applies the icon theme. Set it directly.
      dconf.settings."org/gnome/desktop/interface".icon-theme = config.stylix.icons.dark;

      programs.luciole = {
        enable = true;
        package = inputs.luciole.packages.${system}.default;
      };
    };
}
