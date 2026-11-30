{ lib, ... }:
{
  options.yggdrasil.desktop.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Enable the Yggdrasil graphical user session and Home Manager desktop.";
  };

  imports = import ../../lib/module-dir.nix ./.;
}
