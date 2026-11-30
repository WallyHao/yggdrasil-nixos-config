# Folio's Mako behaviour, with colours derived exclusively from Stylix.
{ config, lib, ... }: {
  config = lib.mkIf config.yggdrasil.desktop.enable {
    systemd.user.services.mako = {
      Unit = {
        Description = "Yggdrasil notification daemon";
        After = [
          "graphical-session.target"
          "niri.service"
        ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "dbus";
        BusName = "org.freedesktop.Notifications";
        ExecStart = lib.getExe config.services.mako.package;
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
    services.mako = {
      enable = true;
      settings = {
        font = "${config.yggdrasil.desktop.fontFamily} ${toString config.yggdrasil.desktop.fontSize}";
        background-color = config.yggdrasil.appearance.colors.base00;
        text-color = config.yggdrasil.appearance.colors.base05;
        # Same frame as the Fuzzel launcher: accent border, 10px corners.
        border-color = config.yggdrasil.appearance.colors.base08;
        border-radius = 10;
        border-size = 3;
        progress-color = "over ${config.yggdrasil.appearance.colors.base08}";
        # Fuzzel's 16px horizontal inset with a 12px vertical inset, tighter gaps
        # between stacked notifications and off the screen edge.
        padding = "12,16";
        margin = 6;
        outer-margin = 16;
        width = 360;
        height = 160;
        max-history = 0;
        default-timeout = 5000;
        anchor = "top-right";
        actions = true;
      };
    };
  };
}
