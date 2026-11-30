{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    systemd.user.services.yggdrasil-wallpaper = {
      Unit = {
        Description = "Yggdrasil solid background";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "niri.service"
        ];
      };
      Service = {
        ExecStart = "${pkgs.swaybg}/bin/swaybg -c ${config.yggdrasil.appearance.colors.base00}";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
