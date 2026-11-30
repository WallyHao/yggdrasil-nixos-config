import ../storage-layout.nix {
  device = (import ./storage-spec.nix).targetDisk;
  labels = {
    espPartition = "ember-esp";
    systemPartition = "ember-system";
    espVolume = "EMBER_EFI";
    systemVolume = "EMBER_SYSTEM";
  };
}
