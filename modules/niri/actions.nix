{
  lib,
  ...
}:
{
  options.yggdrasil.desktop.actions =
    lib.genAttrs
      [
        "launcher"
        "clipboard"
        "controlCenter"
        "session"
        "terminal"
        "fileManager"
        "volumeUp"
        "volumeDown"
        "volumeMute"
        "brightnessUp"
        "brightnessDown"
      ]
      (
        name:
        lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default =
            {
              launcher = [ "fuzzel" ];
              clipboard = [ "yggdrasil-clipboard" ];
              controlCenter = [ "yggdrasil-control" ];
              session = [ "yggdrasil-session" ];
              terminal = [ "foot" ];
              fileManager = [
                "foot"
                "-e"
                "yggdrasil-yazi"
              ];
              volumeUp = [
                "yggdrasil-volume"
                "up"
              ];
              volumeDown = [
                "yggdrasil-volume"
                "down"
              ];
              volumeMute = [
                "yggdrasil-volume"
                "mute"
              ];
              brightnessUp = [
                "yggdrasil-brightness"
                "up"
              ];
              brightnessDown = [
                "yggdrasil-brightness"
                "down"
              ];
            }
            .${name};
          description = "Desktop action backend for ${name}.";
        }
      );
}
