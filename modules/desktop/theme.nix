{
  config,
  lib,
  ...
}:
let
  stylix = config.lib.stylix.colors;
in
{
  options.yggdrasil.appearance = {
    colors = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      readOnly = true;
      description = "Base16 palette shared by the managed desktop components, with leading #.";
    };
  };

  config = {
    yggdrasil.appearance.colors = lib.filterAttrs (
      key: _: builtins.match "base0[0-9A-F]" key != null
    ) stylix.withHashtag;

    gtk.enable = true;
    stylix = {
      enable = true;
      autoEnable = false;

      targets = {
        foot.enable = true;

        # These screens have reviewed Yggdrasil adapters of their own and must
        # not be rewritten by a generic Stylix target.
        fcitx5.enable = false;
        fzf.enable = false;
        waybar.enable = false;
        fuzzel.enable = false;
        mako.enable = false;
        swaylock.enable = true;
        gtk.enable = true;
        nixvim.enable = false;
      };
    };

    assertions = [
      {
        assertion = stylix.scheme != "untitled" && stylix.withHashtag ? base00;
        message = "Home Manager did not receive the reviewed Yggdrasil scheme from the system Stylix configuration.";
      }
    ];
  };
}
