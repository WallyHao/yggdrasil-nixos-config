{
  config,
  lib,
  ...
}:
let
  c = config.yggdrasil.appearance.colors;
  # Satty expects RRGGBBAA; Yggdrasil's palette values already carry the `#`.
  swatch = key: "${c.${key}}ff";
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    # The GTK chrome follows Stylix's GTK target.
    xdg.configFile."satty/config.toml".text = ''
      [general]
      actions-on-enter = ["save-to-clipboard"]
      actions-on-escape = ["exit"]
      no-window-decoration = true

      [font]
      family = "${config.yggdrasil.desktop.fontFamily}"
      style = "Regular"

      [color-palette]
      palette = [
        "${swatch "base08"}"
        "${swatch "base09"}"
        "${swatch "base0A"}"
        "${swatch "base0B"}"
        "${swatch "base0C"}"
        "${swatch "base0D"}"
        "${swatch "base0E"}"
        "${swatch "base05"}"
      ]
    '';
  };
}
