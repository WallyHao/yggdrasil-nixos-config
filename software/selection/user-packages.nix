hostName:
let
  common = {
    packages = [
      "zen"
      "obs-studio"
      "zathura"
      "powertop"
      "powerstat"
      "turbostat"
      "speedtest-cli"
      "tray-tui"
      "uv"
      "oh-my-pi"
    ];
    allowedUnfree = [ ];
  };

  # Use the inventory host name. New hosts inherit only the common selection.
  byHost = {
    huginn.packages = [ "intel-gpu-tools" ];
    mjolnir.packages = [ ];
  };

  host = byHost.${hostName} or { };
in
{
  packages = common.packages ++ (host.packages or [ ]);
  allowedUnfree = common.allowedUnfree ++ (host.allowedUnfree or [ ]);
}
