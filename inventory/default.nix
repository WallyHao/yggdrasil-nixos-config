{
  hosts.huginn = {
    system = "x86_64-linux";
    hostName = "huginn";
    stateVersion = "26.11";
    hostModule = ../hosts/huginn;
    # Shared driver closure first, then the machine's observed facts and
    # overrides. This is the only place that selects hardware policy.
    hardwareModules = [
      ../hosts/hardware/portable.nix
      ../hosts/huginn/hardware.nix
    ];
    users = [ "wallyhao" ];
    storage = import ../hosts/huginn/storage-spec.nix;
  };

  # AMD Ryzen 7 9700X / RTX 3090 desktop recorded in the Folio configuration.
  # Storage stays unbound until its disk identity and layout are inspected, so
  # deployment remains gated in lib/deployment.nix.
  hosts.mjolnir = {
    system = "x86_64-linux";
    hostName = "mjolnir";
    stateVersion = "26.11";
    hostModule = ../hosts/mjolnir;
    hardwareModules = [
      ../hosts/hardware/portable.nix
      ../hosts/mjolnir/hardware.nix
    ];
    users = [ "wallyhao" ];
    storage = import ../hosts/mjolnir/storage-spec.nix;
  };

  users.wallyhao = {
    name = "wallyhao";
    uid = 1000;
    home = "/home/wallyhao";
    loginShell = "zsh";
    extraGroups = [
      "wheel"
      "networkmanager"
      "libvirtd"
    ];
    initialHashedPassword = import ../users/wallyhao/bootstrap-password.nix;
    homeModule = ../users/wallyhao/home.nix;
    homeStateVersion = "26.11";
    persistenceModule = ../users/wallyhao/persistence.nix;
  };
}
