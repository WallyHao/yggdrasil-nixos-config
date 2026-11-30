{
  config,
  inputs,
  ...
}:
let
  cfg = config.yggdrasil;
in
{
  home-manager = {
    # Preserve regular user files when HM first takes ownership during migration.
    backupFileExtension = "pre-yggdrasil";
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = {
      inherit inputs;
    };

    users.${cfg.userName} = {
      imports = [ cfg.homeModule ];

      home = {
        username = cfg.userName;
        homeDirectory = cfg.userHome;
        stateVersion = cfg.homeStateVersion;
      };
    };
  };
}
