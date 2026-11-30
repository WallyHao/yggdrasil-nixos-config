{
  imports = [
    ../../modules/system
    ../../modules/system/nixos-cli.nix
    ../../modules/network
    ../../modules/power.nix
    ../../modules/appearance
    ../../modules/session
    ../../modules/gaming.nix
    ../../modules/system/home-manager.nix
  ];

  services.xserver.enable = false;
}
