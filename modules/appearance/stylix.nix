{
  config,
  lib,
  pkgs,
  ...
}:
let
  themeDir = ../../assets/themes;
  theme = config.yggdrasil.appearance.theme;
  availableThemes = map (lib.removeSuffix ".json") (
    builtins.filter (lib.hasSuffix ".json") (builtins.attrNames (builtins.readDir themeDir))
  );
  source = builtins.fromJSON (builtins.readFile (themeDir + "/${theme}.json"));

  scheme = source.palette // {
    inherit (source) author system variant;
    scheme = source.name;
    slug = theme;
  };
  fontPackage = import ../../packages/lxgw-wenkai-gb.nix { inherit pkgs; };
in
{
  imports = [ ./login.nix ];

  options.yggdrasil.appearance.theme = lib.mkOption {
    type = lib.types.enum availableThemes;
    default = "mulberry";
    description = "Base16 scheme from assets/themes, applied by the system generation.";
  };

  config = {
    stylix = {
      enable = true;
      # Only the reviewed targets are enabled. This keeps Stylix from taking
      # over fonts, GTK/Qt, cursors or software that Yggdrasil configures itself.
      autoEnable = false;
      polarity = source.variant;
      image = null;
      base16Scheme = scheme;
      targets.console.enable = true;
      fonts = {
        monospace = {
          package = fontPackage;
          name = "LXGW WenKai Mono GB";
        };
        sansSerif = {
          package = fontPackage;
          name = "LXGW WenKai GB";
        };
        sizes = {
          desktop = 18;
          popups = 18;
          terminal = 18;
          applications = 18;
        };
      };
    };

    assertions = [
      {
        assertion = scheme.system == "base16";
        message = "Theme ${theme} must be a Base16 scheme.";
      }
      {
        assertion =
          builtins.attrNames source.palette
          == map (digit: "base0${digit}") (lib.stringToCharacters "0123456789ABCDEF")
          && lib.all (color: builtins.match "#[0-9a-fA-F]{6}" color != null) (
            builtins.attrValues source.palette
          );
        message = "Theme ${theme} must define base00 through base0F as six-digit hex colours with a leading #.";
      }
      {
        assertion = builtins.elem source.variant [
          "dark"
          "light"
        ];
        message = "Theme ${theme} must set variant to dark or light.";
      }
    ];
  };
}
