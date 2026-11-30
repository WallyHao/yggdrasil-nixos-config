{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    security.pam.services.swaylock = { };
    programs.dconf.enable = true;
    environment.systemPackages = [ pkgs.brightnessctl ];
  };
}
