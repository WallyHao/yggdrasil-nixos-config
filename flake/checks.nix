{
  inputs,
  self,
  ...
}:
{
  perSystem =
    { pkgs, ... }:
    let
      inventory = import ../inventory;
      deployment = import ../lib/deployment.nix {
        inherit inventory;
      };
      evaluated = import ../inventory/schema.nix {
        lib = inputs.nixpkgs.lib;
        inherit inventory;
      };
      host = evaluated.hosts.huginn;
      mjolnir = evaluated.hosts.mjolnir;

      preview = (import ../lib/mk-host.nix) {
        inherit inputs inventory;
        hostName = "huginn";
        hardwareModules = host.hardwareModules;
        storageModule = ../tests/fixtures/storage.nix;
      };

      mjolnirPreview = (import ../lib/mk-host.nix) {
        inherit inputs inventory;
        hostName = "mjolnir";
        hardwareModules = mjolnir.hardwareModules;
        storageModule = ../tests/fixtures/storage.nix;
      };

      previewToplevel = preview.system.config.system.build.toplevel;
      previewCfg = preview.system.config;
      mjolnirToplevel = mjolnirPreview.system.config.system.build.toplevel;
      mjolnirCfg = mjolnirPreview.system.config;
      mjolnirHmCfg = mjolnirCfg.home-manager.users.wallyhao;
      realCfg = self.nixosConfigurations.huginn.config;
      hmCfg = previewCfg.home-manager.users.wallyhao;
      niriConfig = hmCfg.xdg.configFile."niri/config.kdl".source;
      footConfig = hmCfg.xdg.configFile."foot/foot.ini".source;
      nixvimInit = hmCfg.programs.nixvim.build.initFile;
      nixvimPkg = hmCfg.programs.nixvim.build.package;

      evalResults = import ../tests/eval/default.nix {
        inherit
          inputs
          inventory
          deployment
          ;
      };
      evalJson = builtins.toJSON evalResults;

      vmArgs = {
        inherit
          inputs
          pkgs
          inventory
          ;
      };
    in
    {
      packages.system-preview = previewToplevel;
      packages.system-preview-mjolnir = mjolnirToplevel;
      packages.migration-tool = pkgs.writeShellApplication {
        name = "yggdrasil-migrate-folio-data";
        runtimeInputs = [ pkgs.util-linux ];
        text = ''
          exec ${
            pkgs.python3.withPackages (ps: [ ps.pyyaml ])
          }/bin/python3 ${../scripts/migrate-folio-data.py} --normalizer ${../modules/network/proxy-data.py} "$@"
        '';
      };

      checks = {
        storage-layout =
          assert realCfg.disko.devices.disk.main.device == host.storage.targetDisk;
          assert realCfg.fileSystems."/".fsType == "tmpfs";
          assert realCfg.fileSystems."/nix".device == realCfg.fileSystems."/persist".device;
          assert realCfg.fileSystems."/nix".neededForBoot;
          assert realCfg.fileSystems."/persist".neededForBoot;
          assert realCfg.swapDevices == [ ];
          pkgs.runCommand "yggdrasil-storage-layout" { nativeBuildInputs = [ pkgs.bash ]; } ''
            # Parse only: never execute the real disk's partitioning script.
            bash -n ${realCfg.system.build.diskoScript}
            mkdir -p $out
            cp ${realCfg.system.build.diskoScript} $out/disko-script-reviewed-only
          '';

        eval-contracts = pkgs.runCommand "yggdrasil-eval-contracts" { } ''
          printf '%s\n' '${evalJson}' > $out
        '';

        refresh = pkgs.runCommand "yggdrasil-refresh-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
          touch "$TMPDIR/nixos-cli.toml"
          NIXOS_CLI_CONFIG="$TMPDIR/nixos-cli.toml" ${pkgs.lib.getExe realCfg.programs.nixos-cli.package} --version
          test -f ${realCfg.systemd.units."yggdrasil-nix-gc.service".unit}/yggdrasil-nix-gc.service
          python3 -B ${../tests/refresh.py} ${../modules/maintenance}
          touch $out
        '';

        desktop-config =
          pkgs.runCommand "yggdrasil-desktop-config"
            {
              nativeBuildInputs = [
                pkgs.niri
                pkgs.foot
                pkgs.zsh
                nixvimPkg
              ];
            }
            ''
              export HOME=$TMPDIR
              mkdir -p "$HOME/.local/state"
              niri validate --config ${niriConfig}
              foot --check-config --config ${footConfig}
              ${builtins.head hmCfg.systemd.user.services.yggdrasil-quick-settings.Service.ExecStart} --version
              zsh -n ${../modules/terminal/resources/p10k.zsh}
              zsh -n ${hmCfg.home.file."./.zshrc".source}
              nvim --headless -u ${nixvimInit} -c 'set number?' -c 'qa!' 2>&1 | grep -q 'number'
              touch $out
            '';

        vm-accounts = import ../tests/vm/accounts.nix vmArgs;
        vm-persistence = import ../tests/vm/persistence.nix vmArgs;
        vm-offline-link = import ../tests/vm/offline-link.nix vmArgs;
        vm-desktop = import ../tests/vm/desktop.nix vmArgs;
        vm-user-environment = import ../tests/vm/user-environment.nix vmArgs;
        vm-connectivity = import ../tests/vm/connectivity.nix vmArgs;

        # Cross-machine contract: the shared closure provides both vendors'
        # drivers, while host overlays own PRIME, DRM and KVM policy.
        hardware-profiles =
          assert mjolnirCfg.hardware.cpu.intel.updateMicrocode;
          assert mjolnirCfg.hardware.cpu.amd.updateMicrocode;
          assert builtins.elem "i915" mjolnirCfg.boot.initrd.kernelModules;
          assert builtins.elem "amdgpu" mjolnirCfg.boot.initrd.kernelModules;
          assert mjolnirCfg.hardware.nvidia.open;
          assert builtins.elem "nvidia" mjolnirCfg.services.xserver.videoDrivers;
          assert builtins.elem "amdgpu" mjolnirCfg.services.xserver.videoDrivers;
          assert mjolnirCfg.hardware.nvidia.prime.offload.enable;
          assert mjolnirCfg.hardware.nvidia.prime.amdgpuBusId == "PCI:16:0:0";
          assert mjolnirCfg.hardware.nvidia.prime.nvidiaBusId == "PCI:1:0:0";
          assert mjolnirCfg.yggdrasil.gaming.nvidiaOffload;
          assert mjolnirCfg.yggdrasil.hardware.kvmModule == "kvm-amd";
          assert mjolnirHmCfg.yggdrasil.desktop.ignoreDrmDevice == null;
          assert previewCfg.yggdrasil.hardware.kvmModule == "kvm-intel";
          assert previewCfg.hardware.nvidia.prime.offload.enable;
          assert hmCfg.yggdrasil.desktop.ignoreDrmDevice != null;
          let
            previewDrv = builtins.unsafeDiscardStringContext previewToplevel.drvPath;
            mjolnirDrv = builtins.unsafeDiscardStringContext mjolnirToplevel.drvPath;
          in
          pkgs.runCommand "yggdrasil-hardware-profiles" { } ''
            # Record the evaluated paths only. Building either system belongs
            # to deployment and must not become a check dependency.
            printf '%s\n%s\n' "${previewDrv}" "${mjolnirDrv}" > $out
          '';
      };
    };
}
