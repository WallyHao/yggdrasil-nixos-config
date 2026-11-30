{
  config,
  lib,
  pkgs,
  ...
}:
let
  renderPalette = import ../../lib/render-palette.nix config.yggdrasil.appearance.colors;
  yaziCommand = pkgs.writeShellScriptBin "yggdrasil-yazi" ''
    exec ${pkgs.yazi}/bin/yazi "$@"
  '';
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    home.packages = [
      yaziCommand
      (pkgs.writeShellScriptBin "hearth-yazi" ''exec ${yaziCommand}/bin/yggdrasil-yazi "$@"'')
    ];

    xdg.configFile = {
      "yazi/yazi.toml".text = ''
        [manager]
        ratio = [1, 4, 3]
        show_hidden = false
        linemode = "size"
      '';
      "yazi/theme.toml".text = renderPalette ./yazi/theme.toml;
    };
  };
}
