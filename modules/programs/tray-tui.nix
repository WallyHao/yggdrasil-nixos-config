{
  config,
  lib,
  ...
}:
let
  c = config.yggdrasil.appearance.colors;
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    # tray-tui is a StatusNotifierHost: it renders whatever the session watcher
    # (yggdrasil-input-language) has registered, so no bar tray module is needed.
    # Colours follow the Stylix palette; `reset` keeps the terminal background
    # (foot already paints it from base00).
    xdg.configFile."tray-tui/config.toml".text = ''
      columns = 3
      mouse = false

      [colors]
      bg = "reset"
      bg_focused = "reset"
      fg = "${c.base05}"
      fg_focused = "${c.base06}"
      # Selection must be a filled bar: base02 on base00 is 1.2:1 and reads as
      # "nothing is selected". base0D on base00 is 6.4:1.
      bg_highlighted = "${c.base0D}"
      fg_highlighted = "${c.base00}"
      border_fg = "${c.base03}"
      border_fg_focused = "${c.base0D}"
      border_bg = "reset"
      border_bg_focused = "reset"
    '';
  };
}
