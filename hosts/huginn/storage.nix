import ../storage-layout.nix {
  device = (import ./storage-spec.nix).targetDisk;
  labels = {
    espPartition = "hearth-esp";
    systemPartition = "hearth-system";
    espVolume = "HEARTH_EFI";
    systemVolume = "HEARTH_SYSTEM";
  };
}
