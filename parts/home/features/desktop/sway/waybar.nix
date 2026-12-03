{ ... }:
{
  # Restored from the pre-mango stash: one bar with groups (worldclocks, services,
  # hardware, audio). Replaces swaybar.
  flake.modules.homeManager.desktop-sway-waybar =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Outputs matched by "make model serial": connector names (DP-8, DP-9, ...)
      # change between docks. Waybar has no partial match.
      laptop = "Lenovo Group Limited 0x403C";

      inherit (config.colorscheme) colors;
      inherit (config.stylix) fonts;

      common = {
        layer = "top";
        position = "top";
        height = 32;
        spacing = 4;
        modules-left = [
          "sway/workspaces"
          "sway/mode"
          "custom/scratchpad"
          "custom/meeting-rec"
          "custom/mic"
        ];
        modules-center = [ "group/worldclocks" ];
      };

      baseSize = fonts.sizes.desktop + 4;
      trayIconSize = baseSize;

      workspaces = import ./_workspaces.nix {
        inherit lib colors;
        labelFont = fonts.sansSerif.name;
      };

      pipe = "<span foreground='#${colors.base03}'>|</span>";
      # Text labels, no icons. A bad state adds a suffix ("!" error, "off", "?" warning)
      # so it is readable without relying on waybar's color class.
      iconStateError = "!";
      iconStateWarning = "?";

      waybar-cb = pkgs.writeShellScriptBin "waybar-cb" ''
        if systemctl is-active --quiet cbagentd; then
          printf '{"text":"cb","class":"ok","tooltip":"CB agent running"}\n'
        else
          printf '{"text":"cb %s","class":"error","tooltip":"CB agent not running"}\n' "${iconStateError}"
        fi
      '';

      waybar-tailscale = pkgs.writeShellScriptBin "waybar-tailscale" ''
        DATA=$(${lib.getExe pkgs.tailscale} status --json 2>/dev/null) || DATA=""

        if [ -z "$DATA" ]; then
          printf '{"text":"ts %s","class":"error","tooltip":"tailscale unavailable"}\n' "${iconStateError}"
          exit 0
        fi

        STATE=$(printf '%s' "$DATA" | ${lib.getExe pkgs.jq} -r '.BackendState // "unknown"')
        PEERS=$(printf '%s' "$DATA" | ${lib.getExe pkgs.jq} '[.Peer // {} | to_entries[] | select(.value.Online == true)] | length')

        case "$STATE" in
          Running)
            printf '{"text":"ts","class":"ok","tooltip":"Tailscale up — %s peer(s) online"}\n' "$PEERS"
            ;;
          Stopped)
            printf '{"text":"ts off","class":"off","tooltip":"Tailscale stopped"}\n'
            ;;
          NeedsLogin|NoState)
            printf '{"text":"ts %s","class":"warning","tooltip":"Tailscale: %s"}\n' "${iconStateWarning}" "$STATE"
            ;;
          *)
            printf '{"text":"ts %s","class":"warning","tooltip":"Tailscale: %s"}\n' "${iconStateWarning}" "$STATE"
            ;;
        esac
      '';

      waybar-warp = pkgs.writeShellScriptBin "waybar-warp" ''
        OUT=$(${lib.getExe' pkgs.cloudflare-warp "warp-cli"} status 2>&1) || OUT=""

        case "$OUT" in
          *Connected*)
            printf '{"text":"warp","class":"ok","tooltip":"WARP connected"}\n'
            ;;
          *Disconnected*)
            printf '{"text":"warp off","class":"off","tooltip":"WARP disconnected"}\n'
            ;;
          *Registration*Missing*)
            printf '{"text":"warp %s","class":"warning","tooltip":"WARP not enrolled"}\n' "${iconStateWarning}"
            ;;
          *)
            printf '{"text":"warp %s","class":"error","tooltip":"WARP unavailable"}\n' "${iconStateError}"
            ;;
        esac
      '';

      waybar-cobalto = pkgs.writeShellScriptBin "waybar-cobalto" ''
        RESULT=$(ping -c 1 -W 2 cobalto 2>&1)
        if echo "$RESULT" | grep -q 'time='; then
          LATENCY=$(echo "$RESULT" | grep -oP 'time=\K[0-9.]+')
          printf '{"text":"cobalto","class":"ok","tooltip":"cobalto: %s ms"}\n' "$LATENCY"
        else
          printf '{"text":"cobalto %s","class":"error","tooltip":"cobalto unreachable"}\n' "${iconStateError}"
        fi
      '';

      waybar-mic = pkgs.writeShellScriptBin "waybar-mic" ''
        pactl=${lib.getExe' pkgs.pulseaudio "pactl"}
        # Streams that read an output monitor (cava, desktop-sound recorders) are not the mic.
        monitors=$($pactl list short sources 2>/dev/null | awk '$2 ~ /\.monitor$/ {print $1}')
        count=$($pactl list short source-outputs 2>/dev/null \
          | awk -v m="$monitors" 'BEGIN { n = split(m, a, "\n"); for (i = 1; i <= n; i++) mon[a[i]] = 1 } !($2 in mon)' \
          | wc -l)
        if [ "$count" -gt 0 ]; then
          ${lib.getExe pkgs.jq} -cn --arg t "${pipe} [ mic ]" '{text: $t, class: "critical", tooltip: "Microphone in use"}'
        else
          printf '{"text":""}\n'
        fi
      '';

      waybar-jack = pkgs.writeShellScriptBin "waybar-jack" ''
        if systemctl --user is-active --quiet pipewire; then
          printf '{"text":"jack","class":"ok","tooltip":"JACK (pipewire-jack) running"}\n'
        else
          printf '{"text":"jack %s","class":"error","tooltip":"JACK (pipewire) not running"}\n' "${iconStateError}"
        fi
      '';

      waybar-syncthing = pkgs.writeShellScriptBin "waybar-syncthing" ''
        CONFIG_XML="${config.xdg.configHome}/syncthing/config.xml"
        FALLBACK_XML="$HOME/.local/state/syncthing/config.xml"

        if [ -f "$CONFIG_XML" ]; then
          APIKEY=$(grep -oP '(?<=<apikey>)[^<]+' "$CONFIG_XML" | head -1)
        elif [ -f "$FALLBACK_XML" ]; then
          APIKEY=$(grep -oP '(?<=<apikey>)[^<]+' "$FALLBACK_XML" | head -1)
        fi

        if [ -z "''${APIKEY:-}" ]; then
          printf '{"text":"sync %s","class":"error","tooltip":"Syncthing: API key not found"}\n' "${iconStateError}"
          exit 0
        fi

        DATA=$(${lib.getExe pkgs.curl} -sf -H "X-API-Key: $APIKEY" http://127.0.0.1:8384/rest/system/connections 2>/dev/null) || DATA=""

        if [ -z "$DATA" ]; then
          printf '{"text":"sync %s","class":"error","tooltip":"Syncthing: not reachable"}\n' "${iconStateError}"
          exit 0
        fi

        CONNECTED=$(printf '%s' "$DATA" | ${lib.getExe pkgs.jq} '[.connections // {} | to_entries[] | select(.value.connected == true)] | length')
        printf '{"text":"sync","class":"ok","tooltip":"Syncthing: %s device(s) connected"}\n' "$CONNECTED"
      '';

      waybar-jocalsend-icon = pkgs.writeShellScriptBin "waybar-jocalsend-icon" ''
        printf '{"text":"send","tooltip":"jocalsend"}\n'
      '';

      waybar-jocalsend = pkgs.writeShellScriptBin "waybar-jocalsend" ''
        CHOICE=$(printf 'Send file\nReceive\nOpen TUI' | ${config.launcher.dmenu} --prompt-text "jocalsend")
        [ -z "$CHOICE" ] && exit 0
        case "$CHOICE" in
          "Send file")
            PATH_TO_SEND=$(echo | ${config.launcher.dmenu} --require-match false --prompt-text "file path:")
            [ -z "$PATH_TO_SEND" ] && exit 0
            alacritty -e ${lib.getExe pkgs.jocalsend} send "$PATH_TO_SEND"
            ;;
          "Receive")
            alacritty -e ${lib.getExe pkgs.jocalsend} receive
            ;;
          "Open TUI")
            alacritty -e ${lib.getExe pkgs.jocalsend}
            ;;
        esac
      '';

      waybar-droidcam-icon = pkgs.writeShellScriptBin "waybar-droidcam-icon" ''
        printf '{"text":"cam","tooltip":"droidcam"}\n'
      '';

      waybar-droidcam = pkgs.writeShellScriptBin "waybar-droidcam" ''
        CHOICE=$(printf 'Connect via IP\nConnect via ADB (USB)\nConnect via iOS (usbmuxd)' | ${config.launcher.dmenu} --prompt-text "droidcam")
        [ -z "$CHOICE" ] && exit 0
        case "$CHOICE" in
          "Connect via IP")
            IP=$(echo | ${config.launcher.dmenu} --require-match false --prompt-text "phone ip:")
            [ -z "$IP" ] && exit 0
            alacritty -e droidcam-cli -a -v "$IP" 4747
            ;;
          "Connect via ADB (USB)")
            alacritty -e droidcam-cli -a -v adb 4747
            ;;
          "Connect via iOS (usbmuxd)")
            alacritty -e droidcam-cli -a -v ios 4747
            ;;
        esac
      '';

      # Audio-only meeting recorder: click once to name it and start, click again to stop.
      # Records the default output monitor (them) and the default mic (me), mixed to one mono
      # Opus track. The mic is level-normalised because Meet and other call apps leave it quiet.
      meetingDir = "${config.xdg.userDirs.documents}/Meetings";

      waybar-meeting-rec = pkgs.writeShellScriptBin "waybar-meeting-rec" ''
        state="''${XDG_RUNTIME_DIR:-/tmp}/meeting-rec"
        refresh() { pkill -RTMIN+8 waybar || true; }

        if [ -f "$state" ] && kill -0 "$(head -n1 "$state")" 2>/dev/null; then
          pid=$(head -n1 "$state")
          file=$(tail -n1 "$state")
          kill -INT "$pid"
          # SIGINT lets ffmpeg close the Ogg file; wait so the icon flips only when it is done.
          while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
          rm -f "$state"
          refresh
          ${lib.getExe pkgs.libnotify} "Recording saved" "$file"
          exit 0
        fi

        name=$(echo | ${config.launcher.dmenu} --require-match false --prompt-text "meeting name:")
        [ -z "$name" ] && exit 0
        slug=$(printf '%s' "$name" | tr -cs '[:alnum:]' '-' | sed 's/^-//; s/-$//')
        [ -n "$slug" ] || slug=meeting

        mkdir -p "${meetingDir}"
        file="${meetingDir}/$(date +%F_%H%M)_$slug.ogg"

        setsid ${lib.getExe pkgs.ffmpeg} -nostdin -loglevel error \
          -f pulse -i @DEFAULT_MONITOR@ -f pulse -i @DEFAULT_SOURCE@ \
          -filter_complex '[0]aformat=channel_layouts=mono[them];[1]aformat=channel_layouts=mono,highpass=f=100,dynaudnorm=f=150:g=15:m=12[me];[them][me]amix=inputs=2:normalize=0,alimiter=limit=0.9:level=0,aformat=channel_layouts=mono' \
          -c:a libopus -b:a 32k -application voip "$file" &
        printf '%s\n%s\n' "$!" "$file" > "$state"
        refresh
      '';

      waybar-meeting-rec-status = pkgs.writeShellScriptBin "waybar-meeting-rec-status" ''
        state="''${XDG_RUNTIME_DIR:-/tmp}/meeting-rec"
        if [ -f "$state" ] && kill -0 "$(head -n1 "$state")" 2>/dev/null; then
          ${lib.getExe pkgs.jq} -cn --arg f "$(tail -n1 "$state")" \
            '{text: "REC", class: "recording", tooltip: "Recording: \($f)\nClick to stop"}'
        else
          printf '{"text":"rec","class":"idle","tooltip":"Record a meeting"}\n'
        fi
      '';

      waybar-location-clock = pkgs.writeShellScriptBin "waybar-location-clock" ''
        set -eu

        tz=$(readlink /etc/localtime 2>/dev/null || true)
        case "$tz" in
          *share/zoneinfo/*)
            tz=''${tz##*share/zoneinfo/}
            ;;
          *)
            tz=$(timedatectl show -p Timezone --value 2>/dev/null || true)
            ;;
        esac
        [ -n "$tz" ] || tz="UTC"

        case "$tz" in
          America/Santiago)    city="Santiago" ;;
          America/Los_Angeles) city="Palo Alto" ;;
          Europe/London)       city="London" ;;
          Europe/Paris)        city="Paris" ;;
          Australia/Sydney)    city="Sydney" ;;
          *) city=$(printf '%s' "$tz" | sed 's|.*/||; s|_| |g') ;;
        esac

        time=$(date '+%a %b %d  %H:%M')

        if [ "$tz" = "America/Santiago" ]; then
          class="home"
        else
          class="away"
        fi

        now="$city  ($tz)"
        calendar=$(cal)

        ${lib.getExe pkgs.jq} -cn \
          --arg text "$time" \
          --arg class "$class" \
          --arg now "$now" \
          --arg calendar "$calendar" \
          '{text: $text, class: $class, tooltip: "<tt><small>\($calendar)</small></tt>\n<small>\($now)</small>"}'
      '';

      waybar-scratchpad = pkgs.writeShellScriptBin "waybar-scratchpad" ''
        set -eu

        COUNT=$(${lib.getExe pkgs.jq} '[.. | objects | select(.type == "con" and .scratchpad_state? and .scratchpad_state != "none")] | length' < <(swaymsg -t get_tree))

        if [ "$COUNT" -gt 0 ]; then
          printf '{"text":"scratch %s","class":"has-items","tooltip":"%s window(s) in scratchpad"}\n' "$COUNT" "$COUNT"
        else
          printf '{"text":"scratch","class":"empty","tooltip":"Scratchpad empty"}\n'
        fi
      '';

      locationClockModule = {
        exec = "${lib.getExe waybar-location-clock}";
        interval = 1;
        return-type = "json";
      };

      networkModule = {
        format-wifi = "${pipe} net {essid}";
        format-ethernet = "${pipe} net {ifname}";
        format-disconnected = "${pipe} [ net down ]";
        tooltip-format-wifi = "{essid} ({signalStrength}%)";
        tooltip-format-ethernet = "{ifname}";
        on-click = "alacritty -e wifitui";
      };

      # Module defs shared by the top and bottom bars on eDP-1.
      sharedModules = {
        "sway/workspaces" = workspaces.waybarWorkspaces;

        "sway/mode" = {
          format = "<span style=\"italic\">{}</span>";
        };

        "custom/scratchpad" = {
          exec = "${lib.getExe waybar-scratchpad}";
          interval = 5;
          return-type = "json";
          on-click = "swaymsg scratchpad show";
        };

        tray = {
          icon-size = trayIconSize;
          spacing = 10;
        };

        "custom/location-clock" = locationClockModule;

        clock = {
          format = "{:%a %d %b  %H:%M}";
          tooltip-format = "<tt><small>{calendar}</small></tt>";
        };

        "clock#palo-alto" = {
          timezone = "America/Los_Angeles";
          format = "{:%H:%M}";
          tooltip-format = "Palo Alto, {:%A, %b %d}";
        };

        "clock#london" = {
          timezone = "Europe/London";
          format = "{:%H:%M}";
          tooltip-format = "London, {:%A, %b %d}";
        };

        "clock#paris" = {
          timezone = "Europe/Paris";
          format = "{:%H:%M}";
          tooltip-format = "Paris, {:%A, %b %d}";
        };

        "clock#australia" = {
          timezone = "Australia/Sydney";
          format = "{:%H:%M}";
          tooltip-format = "Sydney, {:%A, %b %d}";
        };

        "clock#santiago" = {
          timezone = "America/Santiago";
          format = "{:%H:%M}";
          tooltip-format = "Santiago, {:%A, %b %d}";
        };

        "clock#utc" = {
          timezone = "UTC";
          format = "{:%H:%M}";
          tooltip-format = "UTC, {:%A, %b %d}";
        };

        "group/worldclocks" = {
          orientation = "horizontal";
          drawer = {
            transition-duration = 300;
            children-class = "drawer-child";
            transition-left-to-right = true;
            click-to-reveal = false;
          };
          modules = [
            "clock"
            "clock#palo-alto"
            "clock#london"
            "clock#paris"
            "clock#australia"
            "clock#santiago"
            "clock#utc"
          ];
        };

        "custom/cb" = {
          exec = "${lib.getExe waybar-cb}";
          interval = 30;
          return-type = "json";
        };

        "custom/tailscale" = {
          exec = "${lib.getExe waybar-tailscale}";
          interval = 15;
          return-type = "json";
        };

        "custom/warp" = {
          exec = "${lib.getExe waybar-warp}";
          interval = 15;
          return-type = "json";
          on-click = "sh -c '${lib.getExe' pkgs.cloudflare-warp "warp-cli"} status | grep -q Disconnected && ${lib.getExe' pkgs.cloudflare-warp "warp-cli"} connect || ${lib.getExe' pkgs.cloudflare-warp "warp-cli"} disconnect'";
          on-click-right = "alacritty --hold -e ${lib.getExe' pkgs.cloudflare-warp "warp-cli"} status";
        };

        "custom/cobalto" = {
          exec = "${lib.getExe waybar-cobalto}";
          interval = 60;
          return-type = "json";
        };

        "custom/sep" = {
          exec = "echo x";
          interval = "once";
          format = pipe;
          tooltip = false;
        };

        "custom/sep#clocks" = {
          exec = "echo x";
          interval = "once";
          format = pipe;
          tooltip = false;
        };

        "custom/mic" = {
          exec = "${lib.getExe waybar-mic}";
          interval = 2;
          return-type = "json";
        };

        "custom/meeting-rec" = {
          exec = "${lib.getExe waybar-meeting-rec-status}";
          interval = 30;
          signal = 8;
          return-type = "json";
          on-click = "${lib.getExe waybar-meeting-rec}";
        };

        "custom/jack" = {
          exec = "${lib.getExe waybar-jack}";
          interval = 30;
          return-type = "json";
        };

        "custom/syncthing" = {
          exec = "${lib.getExe waybar-syncthing}";
          interval = 30;
          return-type = "json";
          on-click = "xdg-open http://127.0.0.1:8384";
        };

        "custom/jocalsend-icon" = {
          exec = "${lib.getExe waybar-jocalsend-icon}";
          interval = "once";
          return-type = "json";
          on-click = "${lib.getExe waybar-jocalsend}";
        };

        "custom/droidcam-icon" = {
          exec = "${lib.getExe waybar-droidcam-icon}";
          interval = "once";
          return-type = "json";
          on-click = "${lib.getExe waybar-droidcam}";
        };

        mpris = {
          format = "${pipe} {dynamic}";
          format-paused = "${pipe} {dynamic}";
          dynamic-len = 28;
        };

        idle_inhibitor = {
          format = "{icon}";
          format-icons = {
            activated = "awake";
            deactivated = "idle";
          };
        };

        "power-profiles-daemon" = {
          format = "{icon}";
          tooltip-format = "Power profile: {profile}";
          format-icons = {
            default = "pwr";
            performance = "perf";
            balanced = "bal";
            power-saver = "save";
          };
        };

        temperature = {
          critical-threshold = 80;
          format = "temp {temperatureC}°C";
          tooltip = true;
        };

        disk = {
          path = "/nix";
          states = {
            warning = 85;
            critical = 95;
          };
          format = "";
          format-warning = "${pipe} [ disk {path} {percentage_used}% ]";
          format-critical = "${pipe} [ disk {path} {percentage_used}% ]";
          tooltip-format = "{used} used / {total} ({percentage_used}%)";
          interval = 30;
        };

        privacy = {
          icon-spacing = 4;
          icon-size = 18;
          transition-duration = 250;
        };

        "group/hardware" = {
          orientation = "horizontal";
          drawer = {
            transition-duration = 300;
            children-class = "drawer-child";
            transition-left-to-right = false;
            click-to-reveal = false;
          };
          modules = [
            "battery"
            "battery#percentage"
            "power-profiles-daemon"
            "temperature"
            "disk"
            "cpu"
            "memory"
          ];
        };

        "group/audio" = {
          orientation = "horizontal";
          drawer = {
            transition-duration = 300;
            children-class = "drawer-child";
            transition-left-to-right = false;
            click-to-reveal = false;
          };
          modules = [
            "pulseaudio"
            "mpris"
            "custom/jack"
            "wireplumber"
          ];
        };

        pulseaudio = {
          format = "${pipe} vol {volume}%";
          format-muted = "${pipe} [ vol muted ]";
          format-bluetooth = "${pipe} bt vol {volume}%";
          on-click = "alacritty -e wiremix";
        };

        wireplumber = {
          format = "wp";
          format-muted = "wp muted";
        };

        "group/services" = {
          orientation = "horizontal";
          drawer = {
            transition-duration = 300;
            children-class = "drawer-child";
            transition-left-to-right = false;
            click-to-reveal = false;
          };
          modules = [
            "custom/cb"
            "custom/tailscale"
            "custom/warp"
            "idle_inhibitor"
            "custom/cobalto"
            "custom/syncthing"
            "custom/jocalsend-icon"
            "custom/droidcam-icon"
            "tray"
          ];
        };

        cpu = {
          states = {
            warning = 70;
            critical = 95;
          };
          format = "${pipe} cpu {usage}%";
          format-warning = "${pipe} [ cpu {usage}% ]";
          format-critical = "${pipe} [ cpu {usage}% ]";
          format-alt = "${pipe} cpu {avg_frequency} GHz";
          tooltip = true;
          interval = 5;
          on-click = "alacritty -e ${pkgs.bottom}/bin/btm";
        };

        memory = {
          states = {
            warning = 75;
            critical = 90;
          };
          format = "${pipe} mem {used:0.1f}G";
          format-warning = "${pipe} [ mem {used:0.1f}G ]";
          format-critical = "${pipe} [ mem {used:0.1f}G ]";
          format-alt = "${pipe} mem {used:0.1f}GiB/{total:0.1f}GiB";
          tooltip-format = "{used:0.1f}G / {total:0.1f}G";
          interval = 5;
          on-click = "alacritty -e ${pkgs.bottom}/bin/btm";
        };

        backlight = {
          format = "bright {percent}%";
        };

        battery = {
          states = {
            warning = 30;
            critical = 15;
          };
          format = "${pipe} bat {capacity}%";
          format-warning = "${pipe} [ bat {capacity}% ]";
          format-critical = "${pipe} [ bat {capacity}% ]";
          format-charging = "${pipe} chg {capacity}%";
          format-plugged = "${pipe} ac {capacity}%";
        };

        "battery#percentage" = {
          states = {
            warning = 30;
            critical = 15;
          };
          format = "{capacity}%";
        };

        network = networkModule;

        bluetooth = {
          format = "${pipe} bt";
          format-on = "${pipe} bt";
          format-off = "";
          format-disabled = "";
          format-connected = "${pipe} bt";
          format-connected-battery = "${pipe} bt {device_battery_percentage}%";
          format-no-controller = "";
          tooltip-format = "{controller_alias}\t{controller_address}\n\n{status}";
          tooltip-format-connected = "{controller_alias}\t{controller_address}\n\n{num_connections} connected\n\n{device_enumerate}";
          tooltip-format-enumerate-connected = "{device_alias}\t{device_address}";
          tooltip-format-enumerate-connected-battery = "{device_alias}\t{device_address}\t{device_battery_percentage}%";
          on-click = "alacritty -e bluetuith";
        };
      };
      # Laptop panel bar: no hardware monitors, no music, no services drawer.
      laptopConfig = pkgs.writeText "waybar-laptop.json" (
        builtins.toJSON (
          common
          // {
            output = laptop;
            modules-right = [
              "network"
              "pulseaudio"
              "battery"
            ];
          }
          // sharedModules
        )
      );
    in
    {
      # Second waybar, only for the laptop panel while it is the only screen.
      # kanshi starts and stops it per profile (see kanshi.nix).
      systemd.user.services.waybar-laptop = {
        Unit = {
          Description = "Waybar on the laptop panel when standalone";
          PartOf = [ "sway-session.target" ];
        };
        Service = {
          ExecStart = "${lib.getExe config.programs.waybar.package} -c ${laptopConfig} -s ${config.xdg.configHome}/waybar/style.css";
          Restart = "on-failure";
          LimitNOFILE = 1048576;
        };
      };

      # swaybar is replaced by waybar.
      wayland.windowManager.sway.config.bars = lib.mkForce [ ];

      programs.waybar = {
        enable = true;

        systemd = {
          enable = true;
          targets = [ "sway-session.target" ];
        };

        settings = [
          # External screens (anything but the laptop panel): the full bar.
          (
            common
            // {
              output = "!${laptop}";
              modules-right = [
                "custom/sep"
                "group/services"
                "disk"
                "cpu"
                "memory"
                "network"
                "bluetooth"
                "group/audio"
                "battery"
              ];
            }
            // sharedModules
          )
        ];

        style = ''

          * {
            font-family: "${fonts.monospace.name}";
            font-size: ${toString baseSize}px;
            border: none;
            border-radius: 0;
          }

          window#waybar {
            background-color: #${colors.base00};
            color: #${colors.base07};
            border: none;
            border-radius: 0;
          }

          window#waybar.hidden {
            opacity: 1;
          }

          /* Bracket style: "[name]" text in the mono font. Focused is bold accent, the rest dim. */
          window#waybar #workspaces button {
            font-family: "${fonts.monospace.name}";
            font-weight: normal;
            padding: 0 2px;
            background-image: none;
            background-color: transparent;
            border: none;
            border-radius: 0;
            box-shadow: none;
            outline: none;
            text-shadow: none;
            border-image: none;
            color: #${colors.base00};
            -gtk-icon-effect: none;
          }

          window#waybar #workspaces button * {
            text-shadow: none;
            font-family: "${fonts.monospace.name}";
            font-weight: inherit;
          }

          window#waybar #workspaces button:hover {
            background-color: transparent;
            background-image: none;
            box-shadow: none;
          }

          window#waybar #workspaces button.focused,
          window#waybar #workspaces button.focused * {
            color: #${colors.base0C};
            font-weight: bold;
          }

          #mode {
            background-color: #${colors.base0E};
            color: #${colors.base00};
            padding: 0 10px;
          }

          #battery,
          #cpu,
          #memory,
          #backlight,
          #network,
          #pulseaudio,
          #bluetooth,
          #language {
            padding: 0 12px;
            color: #${colors.base07};
          }

          #custom-location-clock,
          #clock {
            padding: 0 12px;
            color: #${colors.base07};
            font-weight: 500;
          }

          #custom-location-clock.away {
            color: #${colors.base07};
          }

          #battery.warning:not(.charging),
          #cpu.warning,
          #memory.warning,
          #disk.warning {
            color: #${colors.base09};
          }

          #battery.critical:not(.charging),
          #cpu.critical,
          #memory.critical,
          #disk.critical,
          #network.disconnected,
          #pulseaudio.muted {
            color: #${colors.base08};
          }

          #battery.charging {
            color: #${colors.base0B};
          }

          #cpu {
            color: #${colors.base07};
          }

          #memory {
            color: #${colors.base07};
          }

          #bluetooth.connected {
            color: #${colors.base0D};
          }

          #bluetooth.discovering,
          #bluetooth.discoverable,
          #bluetooth.pairable {
            color: #${colors.base0A};
          }

          #bluetooth.off,
          #bluetooth.disabled {
            color: #${colors.base03};
          }

          #tray > .passive {
            -gtk-icon-effect: dim;
          }

          #tray {
            padding: 0 12px;
            background: #${colors.base0D};
          }

          #tray > .needs-attention {
            -gtk-icon-effect: highlight;
            background-color: #${colors.base0F};
          }

          tooltip {
            background-color: #${colors.base00};
            border: 1px solid #${colors.base0D};
            border-radius: 4px;
          }

          tooltip label {
            color: #${colors.base07};
          }

          #custom-cb,
          #custom-tailscale,
          #custom-warp,
          #custom-cobalto,
          #custom-jack,
          #custom-syncthing,
          #custom-jocalsend-icon,
          #custom-droidcam-icon,
          #custom-meeting-rec,
          #custom-scratchpad {
            padding: 0 12px;
            color: #${colors.base07};
          }

          #custom-meeting-rec.idle {
            color: #${colors.base03};
          }

          #custom-meeting-rec.recording {
            color: #${colors.base08};
          }

          #custom-scratchpad.empty {
            color: #${colors.base03};
          }

          #custom-scratchpad.has-items {
            color: #${colors.base0D};
          }

          #custom-cb.ok,
          #custom-tailscale.ok,
          #custom-warp.ok,
          #custom-cobalto.ok,
          #custom-jack.ok,
          #custom-syncthing.ok {
            color: #${colors.base07};
          }

          #custom-cb.error,
          #custom-tailscale.error,
          #custom-warp.error,
          #custom-cobalto.error,
          #custom-jack.error,
          #custom-syncthing.error {
            color: #${colors.base08};
          }

          #custom-tailscale.warning,
          #custom-warp.warning,
          #custom-syncthing.warning {
            color: #${colors.base09};
          }

          #custom-tailscale.off,
          #custom-warp.off,
          #custom-syncthing.off {
            color: #${colors.base03};
          }

          #custom-syncthing.syncing {
            color: #${colors.base0D};
          }

          #mpris,
          #idle_inhibitor,
          #power-profiles-daemon,
          #custom-mic,
          #custom-sep,
          #temperature,
          #disk,
          #privacy {
            padding: 0 12px;
            color: #${colors.base07};
          }

          #mpris.playing {
            color: #${colors.base0D};
          }

          #mpris.paused {
            color: #${colors.base03};
          }

          #idle_inhibitor.activated {
            color: #${colors.base0A};
          }

          #power-profiles-daemon.performance {
            color: #${colors.base0D};
          }

          #power-profiles-daemon.power-saver {
            color: #${colors.base0C};
          }

          #temperature.critical {
            color: #${colors.base08};
          }

          #custom-mic.critical {
            color: #${colors.base08};
          }

          .privacy-item {
            color: #${colors.base08};
          }

          #group-hardware,
          #group-audio,
          #group-services,
          #group-worldclocks {
            padding: 0;
          }

          .drawer-child {
            padding: 0 12px;
          }
        '';
      };

      home.packages = [
        pkgs.jocalsend
        waybar-cb
        waybar-tailscale
        waybar-warp
        waybar-cobalto
        waybar-jack
        waybar-mic
        waybar-syncthing
        waybar-jocalsend-icon
        waybar-jocalsend
        waybar-droidcam-icon
        waybar-droidcam
        waybar-meeting-rec
        waybar-meeting-rec-status
        waybar-location-clock
        waybar-scratchpad
      ];

      systemd.user.services.waybar.Service.LimitNOFILE = 1048576;
    };
}
