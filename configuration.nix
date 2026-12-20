{ config, pkgs, lib, modulesPath, inputs, ... }:

let
  # Sparrow from emmanuelrosa/btc-clients-nix (pinned in flake.nix)
  policyFile = ./policy/network-kernel-symbols.txt;
  sparrowPkg = inputs.btc-clients-nix.packages.${pkgs.system}.sparrow;

  # Sparrow shows its first-run dialog only when the config carries no mode, and
  # answers "which mode" with it. This image has no network to configure, so the
  # answer is fixed and the question does not need asking. --dir pins the home
  # directory, which also removes any dependence on which XDG directories exist.
  sparrowKiosk = pkgs.writeShellScriptBin "sparrow-kiosk" ''
    home="$HOME/.sparrow"
    install -d -m 700 "$home"
    if [ ! -s "$home/config" ]; then
      ( umask 077; printf '%s\n' '{"mode":"OFFLINE"}' >"$home/config" )
    fi
    exec ${sparrowPkg}/bin/sparrow --dir "$home"
  '';
in
{
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
  ];

  # --- Bootable USB / EFI ---
  isoImage.makeEfiBootable = true;
  isoImage.makeUsbBootable = true;
  isoImage.squashfsCompression = "zstd";
  isoImage.volumeID = "FARADAY";

  # Keep the ISO hash a function of the configuration, not of the commit count.
  # The default label embeds the git revision (and "dirty" when the tree is not
  # clean), so every docs commit - and every harness run, since it writes its
  # own evidence file - produced a new image hash. That made the recorded hash
  # useless as an identity for the bench: you could never tell whether a flash
  # was the image the checks described or just the same image at a later commit.
  # The revision still belongs in the evidence file, which is where provenance
  # is actually read from.
  system.nixos.label = "faraday-prod";
  boot.loader.grub.memtest86.enable = lib.mkForce false; # installer sets plain true

  # --- Undo installer defaults (SECURITY.md F1/F2/F6/F7) ---
  # installation-cd-base sets hardware.enableAllHardware = true (plain), which
  # forces firmware in and adds initrd network drivers (virtio_net etc.).
  # installation-device sets NetworkManager on, sshd on (mkDefault — our false
  # wins), root with EMPTY password, passwordless sudo, docs on (all plain or
  # mkImageMediaOverride). Plain-vs-plain conflicts break eval, so mkForce is
  # required for the contested ones. List options merge by concatenation, so
  # hardware.firmware needs mkForce [ ] to actually be empty.
  hardware.enableAllHardware = lib.mkForce false;
  networking.networkmanager.enable = lib.mkForce false;
  security.sudo.wheelNeedsPassword = lib.mkForce true;
  users.users.root.initialHashedPassword = lib.mkForce "!"; # lock root
  documentation.enable = lib.mkForce false;
  documentation.nixos.enable = lib.mkForce false;
  hardware.firmware = lib.mkForce [ ];
  hardware.enableAllFirmware = false;
  hardware.enableRedistributableFirmware = false;

  # --- Custom kernel: network compiled OUT, camera compiled IN ---
  # Kernel configuration failures are fatal. Runtime verification remains
  # mandatory before trusting the stick (README "Release gate").
  boot.kernelPackages = pkgs.linuxPackagesFor (
    pkgs.linuxKernel.kernels.linux_6_18.override {
      ignoreConfigErrors = false;
      # Forced on every entry: common-config.nix defines AX25/HAMRADIO/WAN at
      # equal priority and the merge aborts. Our policy must win (audit F3).
      structuredExtraConfig = lib.mapAttrs (_: v: lib.mkForce v) (with lib.kernel; {
        # Network OFF — every IP-capable path (audit F3)
        # Remove stale nixpkgs defaults whose parent options are disabled.
        "8139TOO_8129" = unset;
        "8139TOO_PIO" = unset;
        BRIDGE_VLAN_FILTERING = unset;
        NF_TABLES_BRIDGE = unset;
        NVIDIA_SHIELD_FF = unset;
        SCSI_LOWLEVEL_PCMCIA = unset;
        PPP_FILTER = unset;
        PPP_MULTILINK = unset;
        SLIP_COMPRESSED = unset;
        SLIP_SMART = unset;
        RT2800USB_RT53XX = unset;
        RT2800USB_RT55XX = unset;
        RTW88 = unset;
        RTW88_8822BE = unset;
        RTW88_8822CE = unset;
        BT_HCIBTUSB_AUTOSUSPEND = unset;
        BT_HCIBTUSB_MTK = unset;
        BT_HCIUART = unset;
        BT_HCIUART_QCA = unset;
        BT_HCIUART_SERDEV = unset;
        BT_QCA = unset;
        CFG80211_DEBUGFS = unset;
        MAC80211_DEBUGFS = unset;
        WLAN = no;
        WIRELESS = no;
        BT = no;
        ETHERNET = no;
        FIREWIRE = no;
        USB_NET_DRIVERS = no;
        USB_GADGET = no;
        USB_DWC2_DUAL_ROLE = unset;
        USB_DWC3_DUAL_ROLE = unset;
        U_SERIAL_CONSOLE = unset;
        TUN = no;
        MACVLAN = no;
        MACVTAP = unset;
        IPVLAN = no;
        IPVTAP = unset;
        VETH = no;
        BRIDGE = no;
        BONDING = no;
        DUMMY = no;
        VLAN_8021Q = no;
        VIRTIO_NET = no; # VM NICs — do NOT depend on ETHERNET
        VMXNET3 = no;
        VSOCKETS = no;
        USB4 = no;
        PPP = no; # IP over serial modems
        PCCARD = no;
        SLIP = no;
        WAN = no; # common-config sets =yes — WAN core (LAPB/X.25)
        HAMRADIO = no; # common-config sets =yes on <7.1 — amateur-radio core
        AX25 = unset;
        IEEE802154 = no;
        NFC = no;
        MHI_BUS = no; # PCIe WWAN modems (Fibocom/Quectel)
        MHI_BUS_EP = no;
        SCSI_BNX2X_FCOE = no;
        SCSI_BNX2_ISCSI = no;
        SCSI_CXGB3_ISCSI = no;
        # USB_SERIAL / USB_ACM are intentionally KEPT: Jade and some hardware
        # wallet flows use serial. With PPP/SLIP gone there is no IP path.

        # --- Teardown / memory posture (dev branch) ---
        # No hibernation target, no kexec, no sysrq, no raw /dev/mem anywhere in
        # the image, and freed pages zeroed by default. Each parent is disabled
        # and its nixpkgs-supplied children are unset, because
        # ignoreConfigErrors = false turns a stale child into a build failure.
        HIBERNATION = no;
        PM_STD_PARTITION = unset;
        HIBERNATION_COMP_LZO = unset;
        HIBERNATION_COMP_LZ4 = unset;
        KEXEC = no;
        KEXEC_FILE = no;
        # KEXEC_HANDOVER selects KEXEC_FILE, and nixpkgs turns it on from
        # 6.16. A select overrides a forced no, so both must be off.
        KEXEC_HANDOVER = no;
        KEXEC_SIG = unset;
        KEXEC_SIG_FORCE = unset;
        KEXEC_IMAGE_VERIFY_SIG = unset;
        KEXEC_BZIMAGE_VERIFY_SIG = unset;
        MAGIC_SYSRQ = no;
        MAGIC_SYSRQ_DEFAULT_ENABLE = unset;
        MAGIC_SYSRQ_SERIAL = unset;
        DEVMEM = no;
        STRICT_DEVMEM = unset;
        IO_STRICT_DEVMEM = unset;   # nixpkgs wants yes; unavailable without STRICT_DEVMEM
        # KEXEC=no and DEVMEM=no remove KEXEC_CORE and STRICT_DEVMEM from Kconfig,
        # which makes nixpkgs' hard `CRASH_DUMP = yes` and `PROC_VMCORE = yes`
        # impossible. Override them to absent, or the config build fails with
        # "error: unused option".
        CRASH_DUMP = unset;
        PROC_VMCORE = unset;
        KEXEC_JUMP = unset;
        INIT_ON_FREE_DEFAULT_ON = yes;

        # Camera ON — USB webcams (UVC) + laptop internal cameras
        MEDIA_SUPPORT = yes;
        MEDIA_USB_SUPPORT = yes;
        MEDIA_CAMERA_SUPPORT = yes;
        VIDEO_DEV = yes;
        VIDEOBUF2_CORE = yes;
        VIDEOBUF2_VMALLOC = yes;
        VIDEOBUF2_V4L2 = yes;
        USB_VIDEO_CLASS = yes;
        USB_VIDEO_CLASS_INPUT_EVDEV = yes;

        # PCIe/MIPI laptop cameras (Intel IPU3/IPU6 + sensors) as modules.
        # Some need firmware — see README "Cameras".
        VIDEO_OV5693 = module;
        VIDEO_OV8856 = module;
        VIDEO_OV2680 = module;
        VIDEO_HI556 = module;
        VIDEO_HI846 = module;
        VIDEO_OV7251 = module;
      });
    }
  );

  # --- Minimal system ---
  documentation.man.enable = false;
  documentation.info.enable = false;
  programs.bash.completion.enable = false;
  programs.zsh.enable = false;
  programs.fish.enable = false;
  programs.git.enable = false; # installer sets mkDefault true

  services.openssh.enable = false; # beats installer's mkDefault true
  services.printing.enable = false;
  services.avahi.enable = false;
  services.fprintd.enable = false;
  services.pipewire.enable = false;
  services.pulseaudio.enable = false;
  # accounts-daemon stays ON: lightdm wires it in (set-session + wants=);
  # it is local session metadata, not network surface (SECURITY.md #3).
  services.udisks2.enable = false;
  services.upower.enable = false;
  services.gnome.gnome-keyring.enable = false;

  # Logs in RAM only
  services.journald.settings.Journal.Storage = "volatile";

  # --- No networking at all ---
  networking.wireless.enable = false;
  networking.useDHCP = false;
  networking.useNetworkd = false;
  networking.interfaces = { };
  networking.nameservers = [ ];
  systemd.network.enable = false;

  # --- No Bluetooth ---
  hardware.bluetooth.enable = false;
  services.blueman.enable = false;

  # --- Device permissions (audit F9) ---
  # Camera: /dev/video* for the video group only (not world-readable).
  # Hardware wallets: seat-user access to hidraw/usb so HWI works without root
  # (Ledger also gets vendor rules via hardware.ledger). Jade uses usb-serial,
  # which stays available (no IP path over it — PPP/SLIP are compiled out).
  hardware.ledger.enable = true;
  services.udev.extraRules = ''
    KERNEL=="video*", GROUP="video", MODE="0660"
    KERNEL=="hidraw*", TAG+="uaccess"
    SUBSYSTEM=="usb", TAG+="uaccess"
  '';

  # --- Block network modules from loading (defense-in-depth) ---
  boot.blacklistedKernelModules = [
    "iwlwifi" "iwlmvm" "iwldvm"
    "ath9k" "ath9k_htc" "ath10k_core" "ath10k_pci" "ath11k" "ath12k"
    "rtw88xx" "rtw89xx" "rtw88x2ce" "rtw8852" "rtw8851" "rtl8xxxu" "rtl8192ce" "rtl8821ae"
    "mt76" "mt7601u" "mt7610e" "mt7921e" "mt7928e" "mt7920"
    "brcmfmac" "brcm80211" "b43" "b43legacy" "ssb" "bcma"
    "bluetooth" "btusb" "btbcm" "btrtl" "btsdio" "btintel" "btmtk" "btqca" "bcm203x" "bluez"
    "r8169" "r8168" "e1000e" "igb" "ixgbe" "tg3" "bnx2" "atl1c" "alx" "stmmac" "8139cp" "8139too" "forcedeth" "sky2"
    "usbnet" "ax8817x" "ax88179_178a" "cdc_ether" "cdc_eem" "dm9601" "sr9700" "smsc75xx" "smsc95xx" "rndis_host" "cx82310" "kalmia" "qmi_wwan" "sierra" "mcs7830" "rndis_wlan"
    "virtio_net" "vmxnet3" "thunderbolt" "usb4" "ppp_generic" "slip"
    # Audio is not used on a signer, and nixpkgs builds the Intel DSP driver as
    # a module. It loads on any modern laptop, fails probe because no SOF
    # firmware is shipped (by design), and prints
    # "sof_probe_work failed err: -2" to the console in front of the user.
    # Blacklisting removes the driver and the error; it also keeps a plugged-in
    # USB audio device from doing anything.
    "snd_hda_intel" "snd_hda_codec_hdmi" "snd_sof_pci" "snd_sof_acpi"
    "snd_usb_audio" "snd_soc_skl" "snd_soc_sst_acpi"
  ];

  # --- Minimal initrd: only storage + USB needed to boot ---
  # (With enableAllHardware=false our list stands alone — no virtio_net etc.)
  boot.initrd.availableKernelModules = [
    "xhci_pci" "ehci_pci" "usb_storage" "sd_mod" "sr_mod" "nvme" "ahci" "vfat" "ext4"
  ];
  boot.initrd.kernelModules = [ ];
  boot.initrd.compressor = "zstd";
  boot.kernelParams = [ "quiet" "loglevel=3" "udev.log_priority=3" "vt.global_cursor_default=0" ];
  # Errors stay visible: the teardown result is printed on this console and is
  # the evidence for test A. Everything below err level stays out of the user's
  # view.
  boot.consoleLogLevel = 3;

  # --- Kernel hardening (audit F11) ---
  boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "kernel.yama.ptrace_scope" = 1;
    "perf_event_paranoid" = 3;
  };

  # --- Signer UX: i3 kiosk, Sparrow fullscreen ---
  services.xserver.enable = true;
  services.xserver.displayManager.lightdm.enable = true;
  services.displayManager.autoLogin.enable = true;
  services.displayManager.autoLogin.user = "nixos";
  services.displayManager.defaultSession = "none+i3";
  services.xserver.windowManager.i3.enable = true;
  services.xserver.excludePackages = [ pkgs.xterm ];
  # The NixOS i3 module takes a config FILE (configFile), not an attrs set
  # (that is Home Manager's API). This file is the whole kiosk shell.
  services.xserver.windowManager.i3.configFile = pkgs.writeText "i3-config" ''
    set $mod Mod4
    font pango:monospace 10

    bindsym $mod+f fullscreen toggle
    bindsym $mod+t exec ${pkgs.alacritty}/bin/alacritty
    bindsym $mod+q kill
    bindsym $mod+Shift+e exit
    bindsym $mod+Shift+c reload

    exec --no-startup-id ${sparrowKiosk}/bin/sparrow-kiosk

    for_window [class="Sparrow"] fullscreen enable
  '';

  # --- Signer tools: Sparrow + diagnostics ---
  environment.systemPackages = [
    sparrowPkg
    pkgs.v4l-utils
    pkgs.zbar
    pkgs.alacritty
    # Air-gap self-test — prints FARADAY: SEALED (see README "Release gate")
    (pkgs.writeShellScriptBin "verify-airgap" (builtins.readFile (pkgs.replaceVars ./verify-airgap { inherit policyFile; })))
  ];

  # --- Amnesic / Tails-like: no persistence, no swap ---
  swapDevices = [ ];
  boot.tmp.useTmpfs = true;
  # 26.11 changes the default to false; no pool is ever imported here.
  boot.zfs.forceImportRoot = false;

  nix.settings.auto-optimise-store = true;
  nix.settings.warn-dirty = false;

  system.stateVersion = "25.11";
}
