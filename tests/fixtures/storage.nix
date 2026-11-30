# Same layout as the laptop, on a virtual disk only. A smaller ESP leaves
# space on the test driver's small disposable disk.
import ../../hosts/storage-layout.nix {
  labels = {
    espPartition = "hearth-esp";
    systemPartition = "hearth-system";
    espVolume = "HEARTH_EFI";
    systemVolume = "HEARTH_SYSTEM";
  };
  device = "/dev/vda";
  espSize = "512M";
}
