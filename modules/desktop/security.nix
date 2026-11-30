{
  config,
  lib,
  pkgs,
  ...
}:
let
  lock = pkgs.writeShellApplication {
    name = "yggdrasil-lock-start";
    runtimeInputs = [
      pkgs.systemd
      pkgs.wl-clipboard
      pkgs.swaylock
    ];
    text = ''
      systemctl --user stop yggdrasil-clipboard-watch.service wl-clip-persist.service
      wl-copy --clear || true
      if ! swaylock --daemonize; then
        systemctl --user start yggdrasil-clipboard-watch.service wl-clip-persist.service
        exit 1
      fi
    '';
  };
  resumeClipboard = pkgs.writeShellApplication {
    name = "yggdrasil-lock-finished";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      if systemctl --user is-active --quiet graphical-session.target; then
        systemctl --user start yggdrasil-clipboard-watch.service wl-clip-persist.service
      fi
    '';
  };
in
{
  config = lib.mkIf config.yggdrasil.desktop.enable {
    programs.swaylock.enable = true;
    services.swayidle = {
      enable = true;
      events.before-sleep = "${pkgs.systemd}/bin/systemctl --user start yggdrasil-lock.service";
      timeouts = [
        {
          timeout = 300;
          command = "${pkgs.systemd}/bin/systemctl --user start yggdrasil-lock.service";
        }
        {
          timeout = 600;
          command = "${pkgs.niri}/bin/niri msg action power-off-monitors";
          resumeCommand = "${pkgs.niri}/bin/niri msg action power-on-monitors";
        }
      ];
    };
    systemd.user.services.yggdrasil-lock = {
      Unit = {
        Description = "Yggdrasil screen lock";
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        Type = "forking";
        ExecStart = "${lock}/bin/yggdrasil-lock-start";
        ExecStopPost = "${resumeClipboard}/bin/yggdrasil-lock-finished";
        TimeoutStartSec = 15;
      };
    };
    systemd.user.services.yggdrasil-polkit = {
      Unit = {
        Description = "Yggdrasil Polkit authentication agent";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "niri.service"
        ];
      };
      Service = {
        ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
