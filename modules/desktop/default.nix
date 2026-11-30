{
  config,
  lib,
  osConfig,
  ...
}:
{
  options.yggdrasil.desktop.enable = lib.mkOption {
    type = lib.types.bool;
    default = osConfig.yggdrasil.desktop.enable or true;
    description = "Bridge the system desktop switch into the Home Manager environment.";
  };

  options.yggdrasil.desktop.ignoreDrmDevice = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = osConfig.yggdrasil.hardware.ignoreDrmDevice or null;
    description = ''
      DRM device path Niri should ignore. Defaults to the host hardware policy;
      leave null on a machine whose discrete GPU drives the display.
    '';
  };

  options.yggdrasil.desktop.modifier = lib.mkOption {
    type = lib.types.str;
    default = "Super";
    description = "Niri modifier name used by the managed keybindings.";
  };

  options.yggdrasil.desktop.fontFamily = lib.mkOption {
    type = lib.types.str;
    default = config.stylix.fonts.monospace.name;
    readOnly = true;
    description = "Font family for the bar, notifications and input method.";
  };

  options.yggdrasil.desktop.fontSize = lib.mkOption {
    type = lib.types.int;
    default = config.stylix.fonts.sizes.desktop;
    readOnly = true;
    description = "Point size for the bar, notifications and input method.";
  };

  imports = import ../../lib/module-dir.nix ./.;
}
