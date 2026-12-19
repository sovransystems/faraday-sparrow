# Faraday Sparrow — internal disk isolation.
#
# Design intent (plan layer 2, "strongest version"): make the persistent block
# devices of the host laptop unavailable to the signing session instead of
# merely hidden from the user.
#
# Honest scope:
#
#   * This keeps the internal SATA/NVMe controller drivers from being
#     auto-loaded, so internal disks do not appear as block devices. That is a
#     real reduction, not a UI restriction.
#   * It cannot stop an explicit `modprobe` by root, and it does not cover a
#     disk attached through a USB enclosure: `usb_storage` must stay in the
#     image, because the signer boots from it.
#   * The production profile removes root access paths (no sudo, no terminal,
#     no package manager), so a session has no supported way to reverse this.
#
# Verify on hardware: `lsblk` shows only the boot stick and `/dev/loop*`, and
# the boot stick still boots.
{ config, lib, ... }:

let
  cfg = config.faraday.diskIsolation;
in
{
  options.faraday.diskIsolation = {
    enable = lib.mkEnableOption "keep internal SATA/NVMe block devices out of the session";

    extraModules = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Additional storage controller modules to blacklist for unusual hardware.
        Confirm with `lsblk` that the boot stick is still visible.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    boot.blacklistedKernelModules = [
      # NVMe host controllers
      "nvme"
      "nvme_core"
      # SATA / PATA host controllers
      "ahci"
      "ata_piix"
      "pata_acpi"
      "sata_mv"
      "sata_nv"
      "sata_sil"
      "sata_sil24"
      "sata_sis"
      "sata_uli"
      "sata_via"
      "sata_vsc"
      # SD/MMC readers on laptops
      "sdhci"
      "sdhci_acpi"
      "sdhci_pci"
    ] ++ cfg.extraModules;

    # sd_mod and usb_storage stay: they carry the boot stick.
  };
}
