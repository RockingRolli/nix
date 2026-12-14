{ config, lib, pkgs, ... }:

# Zellij, with zjstatus in place of the tab bar. Its left end shows the hostname
# on a per-host color, so it is clear which machine a session runs on.
let
  # Tokyo Night, to match the zellij theme below.
  colors = {
    bg = "#1a1b26";
    fg = "#c0caf5";
    dim = "#565f89";
    highlight = "#292e42";
    blue = "#7aa2f7";
  };

  # Dev VMs share one config and get their hostname at boot, so the color is
  # picked at runtime: from the table, or from a hash of the name for any other
  # host. Prints zjstatus style directives (rendermode "dynamic").
  hostBadge = pkgs.writeShellScript "zellij-host-badge" ''
    host=$(< /proc/sys/kernel/hostname)
    case $host in
      desktop-work) color="#7aa2f7" ;;  # blue
      laptop)       color="#7dcfff" ;;  # cyan
      dev-desktop)  color="#bb9af7" ;;  # magenta
      tepavi-dev)   color="#ff9e64" ;;  # orange
      *)
        palette=("#9ece6a" "#e0af68" "#f7768e" "#73daca" "#2ac3de" "#ff007c")
        sum=$(printf %s "$host" | ${pkgs.coreutils}/bin/cksum | ${pkgs.coreutils}/bin/cut -d' ' -f1)
        color=''${palette[sum % ''${#palette[@]}]}
        ;;
    esac
    printf '#[bg=%s,fg=${colors.bg},bold] %s ' "$color" "$host"
  '';

  # Zellij stores granted plugin permissions per plugin path. A stable path
  # outside the store keeps them across zjstatus updates.
  zjstatusPath = "${config.xdg.configHome}/zellij/plugins/zjstatus.wasm";

  zjstatus = ''
    plugin location="file:${zjstatusPath}" {
        color_bg        "${colors.bg}"
        color_fg        "${colors.fg}"
        color_dim       "${colors.dim}"
        color_highlight "${colors.highlight}"
        color_blue      "${colors.blue}"

        format_left   "{command_host}#[fg=$blue,bold] {session} "
        format_center "{tabs}"
        format_right  "{datetime}"
        format_space  ""

        // Leave pane frames to zellij's own setting.
        hide_frame_for_single_pane "false"

        tab_normal "#[fg=$dim] {index}:{name} "
        tab_active "#[fg=$fg,bg=$highlight,bold] {index}:{name} "

        command_host_command    "${hostBadge}"
        command_host_format     "{stdout}"
        command_host_interval   "0"
        command_host_rendermode "dynamic"

        datetime          "#[fg=$dim] {format} "
        datetime_format   "%H:%M"
        datetime_timezone "Europe/Berlin"
    }
  '';

  # The status column. docker and systemctl deliberately come from the host's
  # PATH. The build runs flake8 over it.
  sidebar = pkgs.writers.writePython3Bin "zellij-sidebar" {
    flakeIgnore = [ "E501" ];
  } (builtins.readFile ./zellij/sidebar.py);

  # The body of every tab: zjstatus on top, zellij's status bar at the bottom,
  # and with sidebar arguments (null for none) a status column on the right.
  tabTemplate = sidebarArgs: ''
    pane size=1 borderless=true {
        ${zjstatus}
    }
    ${if sidebarArgs != null then ''
      pane split_direction="vertical" {
          pane focus=true { children; }
          pane size=32 name="status" command="${lib.getExe sidebar}" {
              args ${lib.concatMapStringsSep " " (a: ''"${a}"'') sidebarArgs}
          }
      }
    '' else "children"}
    pane size=1 borderless=true {
        plugin location="status-bar"
    }
  '';

  layout = sidebarArgs: ''
    layout {
        default_tab_template {
            ${tabTemplate sidebarArgs}
        }
    }
  '';

  # Only the default layout gets the tiled swap layouts. zellij 0.46 cannot
  # apply them once `children` sits inside a split, as it does next to the
  # sidebar, and with no swap file at all it falls back to its built-in ones,
  # which then split the sidebar column. So the sidebar layout gets the
  # floating ones alone: Alt+[ and Alt+] do nothing for tiled panes there.
  swapTiled = builtins.replaceStrings [ "@ui@" ] [ (tabTemplate null) ]
    (builtins.readFile ./zellij/swap-tiled.kdl);
  swapFloating = builtins.readFile ./zellij/swap-floating.kdl;
in
{
  # Pin a theme with fixed RGB values. Without one Zellij falls back to its
  # default theme, which draws dim text in terminal palette greys, and the DMS
  # palette's ANSI black equals the background, so that text disappears.
  # Owning config.kdl here is safe for the welcome dialog: its "don't show
  # again" state lives in ~/.local/share/zellij, not in the config.
  # force: Zellij writes config.kdl itself (on first run, or when a tip or
  # the settings screen saves), so a stray copy blocks activation otherwise.
  xdg.configFile."zellij/config.kdl".force = true;
  programs.zellij = {
    enable = true;
    settings = {
      theme = "tokyo-night-dark";
      show_startup_tips = false;
      show_release_notes = false;
      ui.pane_frames.rounded_corners = true;
    };
  };

  xdg.configFile."zellij/plugins/zjstatus.wasm".source = pkgs.zellijPlugins.zjstatus;

  # The built-in default layout, with zjstatus where the tab bar was. New
  # sessions only: running ones keep the layout they started with.
  xdg.configFile."zellij/layouts/default.kdl".text = layout null;
  xdg.configFile."zellij/layouts/default.swap.kdl".text = swapTiled + "\n" + swapFloating;

  # For tepavi: the same with a status column on the right, showing its
  # compose containers and the claude-rc user unit (see zellij/sidebar.py).
  # Chosen explicitly, `zellij -l tepavi`; `wss tepavi` does that on
  # tepavi-dev. Opening a pane while the sidebar has focus splits the sidebar.
  xdg.configFile."zellij/layouts/tepavi.kdl".text = layout [ "--project" "tepavi" "claude-rc" ];
  xdg.configFile."zellij/layouts/tepavi.swap.kdl".text = swapFloating;
}
