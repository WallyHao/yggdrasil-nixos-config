{
  inputs,
  inventory,
  hostName,
  hardwareModules,
  storageModule ? null,
  extraModules ? [ ],
  usePersistenceModule ? true,
}:
let
  lib = inputs.nixpkgs.lib;
  evaluated = import ../inventory/schema.nix {
    inherit lib inventory;
  };
  host = evaluated.hosts.${hostName};
  userName = builtins.head host.users;
  user = evaluated.users.${userName};

  identityModule =
    { ... }:
    {
      yggdrasil.hostName = host.hostName;
      yggdrasil.stateVersion = host.stateVersion;
      yggdrasil.userName = user.name;
      yggdrasil.userUid = user.uid;
      yggdrasil.userHome = user.home;
      yggdrasil.initialHashedPassword = user.initialHashedPassword;
      yggdrasil.userExtraGroups = user.extraGroups;
      yggdrasil.homeModule = user.homeModule;
      yggdrasil.homeStateVersion = user.homeStateVersion;
    };

  persistenceModules = lib.optional usePersistenceModule user.persistenceModule;
  storageModules =
    lib.optional (storageModule != null) inputs.disko.nixosModules.disko
    ++ lib.optional (storageModule != null) storageModule;

  modules = [
    inputs.preservation.nixosModules.preservation
    inputs.stylix.nixosModules.stylix
    inputs.nixos-cli.nixosModules.nixos-cli
    host.hostModule
  ]
  ++ hardwareModules
  ++ [
    identityModule
    inputs.home-manager.nixosModules.home-manager
  ]
  ++ persistenceModules
  ++ storageModules
  ++ extraModules;

  system = lib.nixosSystem {
    inherit (host) system;
    specialArgs = { inherit inputs; };
    modules = modules;
  };
in
{
  inherit
    host
    user
    modules
    system
    ;
}
