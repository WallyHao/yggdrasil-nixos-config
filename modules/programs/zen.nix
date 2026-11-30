{
  config,
  lib,
  ...
}:
let
  # The persisted Zen profile created by the original profile migration.
  profile = "eryfevl7.Default Profile";
  polarity = config.stylix.polarity;
  light = polarity == "light";
  renderPalette = import ../../lib/render-palette.nix (
    config.yggdrasil.appearance.colors
    // {
      inherit polarity;
      systemDark = if light then "0" else "1";
      scheme = if light then "1" else "0";
    }
  );
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    home.file = {
      ".config/zen/${profile}/chrome/userChrome.css".text = renderPalette ./zen/userChrome.css;
      ".config/zen/${profile}/chrome/userContent.css".text = renderPalette ./zen/userContent.css;
      ".config/zen/${profile}/user.js".text = renderPalette ./zen/user.js;
    };
  };
}
