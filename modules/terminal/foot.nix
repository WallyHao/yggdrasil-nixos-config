{
  config,
  lib,
  ...
}:
let
  stylix = config.lib.stylix.colors;
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    programs.foot = {
      enable = true;
      server.enable = false;
      settings = {
        main.pad = "15x15";

        cursor = {
          style = "block";
          blink = "no";
        };

        "colors-${config.stylix.polarity}" = {
          cursor = "${stylix.base00} ${stylix.base05}";
          selection-background = stylix.base02;
          selection-foreground = stylix.base05;
        };
      };
    };

    home.file."Pictures/Screenshots/.keep".text = "";
  };
}
