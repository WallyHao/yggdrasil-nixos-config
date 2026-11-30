{
  imports = [
    ../../suites/nixos/workstation.nix
    ./power.nix
  ];

  # Steam/Proton stack on the RTX 4060. VM checks override this to false.
  yggdrasil.gaming = {
    enable = true;
    # Hybrid laptop: i915 drives the panel, the RTX 4060 renders on request.
    nvidiaOffload = true;
  };

  # Isaac Sim / Isaac Lab is desktop-only (RTX 3090). Leave
  # yggdrasil.isaac.enable at its default (false) so the laptop does not pull the
  # FHS environment or its launchers.
}
