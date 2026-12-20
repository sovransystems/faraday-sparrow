# Faraday Sparrow — production profile.
#
# Layered on top of ./configuration.nix (which stays the development profile).
# Build it with:
#
#   nix build .#nixosConfigurations.faraday-prod.config.system.build.isoImage
#
# What this profile changes, relative to the development image:
#
#   1. no terminal, no package manager, no sudo, no installer tooling
#   2. a dedicated session user with a RAM-backed home, console logins locked
#   3. device permissions narrowed to the camera only
#   4. internal disks kept out of the kernel's block layer
#   5. RAM-only session state, read-only boot media, explicit teardown
#
# What it does not change: the kernel network policy, the air-gap release gate
# (`verify-airgap`), and the artifacts policy. Those stay identical to the
# development image so that one verification procedure covers both.
{ config, lib, pkgs, inputs, ... }:

let
  sparrowPkg = inputs.btc-clients-nix.packages.${pkgs.system}.sparrow;
  sessionUser = "signer";
  policyFile = ../policy/network-kernel-symbols.txt;

  # The gates the user should never have to run by hand. verify-airgap and
  # faraday-verify-media were already in the image; faraday-verify-volatile was
  # written but never packaged, so it could not be run at all.
  # The gates need tools the production profile deliberately trims from the
  # system path, so each wrapper carries its own. Missing zcat/ip/lsmod turned
  # a healthy machine into 'air gap FAILED' until this was fixed.
  gatePath = lib.makeBinPath (
    with pkgs;
    [
      coreutils
      gawk
      glibc.bin # getent
      gnugrep
      gzip # zcat for /proc/config.gz
      iproute2 # ip
      kmod # lsmod
      systemd # systemctl
      util-linux # findmnt, lsblk, blockdev
    ]
  );

  verifyAirgap = pkgs.writeShellScriptBin "verify-airgap" ''
    export PATH="${gatePath}:$PATH"
    ${builtins.readFile (pkgs.replaceVars ../verify-airgap { inherit policyFile; })}
  '';

  verifyVolatile = pkgs.writeShellScriptBin "faraday-verify-volatile" ''
    export PATH="${gatePath}:$PATH"
    ${builtins.readFile ../scripts/faraday-verify-volatile}
  '';

  # Content check of the medium. Content-addressed packaging keeps the common
  # tools on PATH without depending on the trimmed system profile.
  usbDigest = pkgs.writeShellScriptBin "faraday-usb-digest" ''
    export PATH="${gatePath}:$PATH"
    ${builtins.readFile ../scripts/faraday-usb-digest}
  '';

  sessionReport = pkgs.writeShellScriptBin "faraday-session-report" ''
    ${builtins.readFile (pkgs.replaceVars ../scripts/faraday-session-report {
      pathPkgs = lib.makeBinPath (
        with pkgs;
        [
          coreutils
          findutils
          gawk
          util-linux
        ]
      );
    })}
  '';

  # Sparrow is launched only through this wrapper, so the session has exactly
  # one entry point and no shell.
  sparrowSession = pkgs.writeShellScriptBin "faraday-sparrow" ''
    export HOME=${config.faraday.volatileState.sessionHome}
    export XDG_CONFIG_HOME="$HOME/.config"
    export XDG_CACHE_HOME="$HOME/.cache"
    export XDG_DATA_HOME="$HOME/.local/share"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"

    # Fail closed. A gate that failed at boot means this machine is not the
    # device the user thinks it is, so Sparrow does not open and the reason is
    # on screen in one sentence.
    status=$(${pkgs.coreutils}/bin/cat /run/faraday/preflight.status 2>/dev/null || echo MISSING)
    if [ "$status" != "OK" ]; then
      # The reason travels with the message. The console block is gone by the
      # time the kiosk starts, so a bare "pre-flight FAILED" leaves the user -
      # and whoever they report to - with nothing to act on.
      reason=$(${pkgs.coreutils}/bin/cat /run/faraday/preflight.reason 2>/dev/null \
        | ${pkgs.coreutils}/bin/head -n2 | ${pkgs.coreutils}/bin/tr '\n' ' ')
      [ -n "$reason" ] || reason="reason unavailable; see /run/faraday/*.log"
      ${pkgs.i3}/bin/i3-nagbar -t error -m \
        "FARADAY: pre-flight $status - $reason  Do not sign on this machine. Power it off and report this message." &
      exec ${pkgs.coreutils}/bin/sleep infinity
    fi

    exec ${sparrowPkg}/bin/sparrow "$@"
  '';
in
{
  imports = [
    ../modules/volatile-state.nix
    ../modules/teardown.nix
    ../modules/immutable-media.nix
    ../modules/disk-isolation.nix
    ../modules/preflight.nix
  ];

  faraday = {
    volatileState = {
      enable = true;
      sessionHome = "/home/${sessionUser}";
      sessionUser = sessionUser;
    };
    teardown = {
      enable = true;
      sessionUser = sessionUser;
    };
    immutableMedia.enable = true;
    diskIsolation.enable = true;

    # Three gates, three lines on the console, before anything else can start.
    preflight = {
      enable = true;
      checks = [
        {
          name = "airgap";
          label = "air gap";
          ok = "SEALED";
          detail = "no network drivers, no radios, no network daemons";
          command = "${verifyAirgap}/bin/verify-airgap";
        }
        {
          name = "media";
          label = "boot USB";
          ok = "READ-ONLY";
          detail = "booted from the stick, mounted read-only, no writable overlay";
          command = "${config.faraday.immutableMedia.verifyMediaPackage}/bin/faraday-verify-media";
        }
        {
          name = "storage";
          label = "storage";
          ok = "CLEAN";
          detail = "no other disk visible, no swap, no hibernate";
          command = "${verifyVolatile}/bin/faraday-verify-volatile";
        }
      ];

      # Not in the default path: reads ~1.3 GiB. Add faraday.verify=1 on the
      # boot command line (systemd-boot: press 'e') to print the medium's digest
      # and compare it with what you measured after flashing.
      digest = {
        label = "USB digest";
        command = "${usbDigest}/bin/faraday-usb-digest";
        kernelFlag = "faraday.verify=1";
      };
    };
  };

  # --- 1. No runtime tooling to modify the image --------------------------
  # nix.enable = false removes the Nix CLI and nix-daemon from the image
  # (nixpkgs: nixos/modules/services/system/nix-daemon.nix); the store stays.
  nix.enable = lib.mkForce false;

  # perl/rsync/strace are irrelevant to a signing session.
  environment.defaultPackages = lib.mkForce [ ];

  security.sudo.enable = lib.mkForce false;

  # Keep only what the kiosk needs: this drops the installer tooling and the
  # development terminal added by ./configuration.nix.
  #
  # v4l-utils and zbar are kept on purpose. They are the V4L2/QR userland that
  # the camera path may depend on, and camera operation cannot be verified
  # without the target hardware. Remove them only after test A on hardware
  # shows QR scanning still works without them.
  environment.systemPackages = lib.mkForce [
    sparrowPkg
    pkgs.v4l-utils
    pkgs.zbar
    sessionReport
    verifyAirgap
    verifyVolatile
    usbDigest
  ];

  # --- 2. Session user, no console access ---------------------------------
  users.groups.${sessionUser} = { };

  users.users.${sessionUser} = {
    isNormalUser = true;
    group = sessionUser;
    extraGroups = [ "video" ];
    home = "/home/${sessionUser}";
    # Locked password: the graphical session is reached by autologin only.
    # ('!' is not a valid crypt hash, so password logins fail closed.)
    initialHashedPassword = lib.mkForce "!";
  };

  # The development account keeps existing (the installer profile creates it)
  # but cannot be logged into.
  users.users.nixos.initialHashedPassword = lib.mkForce "!";

  services.getty.autologinUser = lib.mkForce null;
  services.getty.helpLine = lib.mkForce "";

  # --- 3. Device permissions: camera only --------------------------------
  # No hardware-wallet support in this profile: the workflow is SeedQR in,
  # PSBT QR out. That removes hidraw/usb-serial access and the broad
  # `SUBSYSTEM=="usb", TAG+="uaccess"` rule from the development image.
  hardware.ledger.enable = lib.mkForce false;

  services.udev.extraRules = lib.mkForce ''
    KERNEL=="video*", GROUP="video", MODE="0660"
  '';

  # --- 4. Kiosk shell -----------------------------------------------------
  # 25.11 renamed this away from `services.xserver.displayManager`.
  services.displayManager.autoLogin.user = lib.mkForce sessionUser;

  services.xserver.windowManager.i3.configFile = lib.mkForce (
    pkgs.writeText "i3-config-signer" ''
      set $mod Mod4
      font pango:monospace 10

      # No terminal binding, no window-kill binding, no "exit i3" binding.
      bindsym $mod+f fullscreen toggle

      # Power off through logind (polkit allows the active local session).
      # This is the normal teardown entry point.
      bindsym $mod+Shift+p exec ${pkgs.systemd}/bin/systemctl poweroff

      exec --no-startup-id ${sparrowSession}/bin/faraday-sparrow

      for_window [class="Sparrow"] fullscreen enable
    ''
  );

  # --- 5. Additional hardening -------------------------------------------
  # Only differences from ./configuration.nix: sysctl keys may be defined once,
  # and the shared keys already live there.
  boot.kernel.sysctl = {
    "kernel.yama.ptrace_scope" = lib.mkForce 3; # dev image: 1
    "kernel.randomize_va_space" = 2;
  };

  # No remote or local maintenance paths.
  services.openssh.enable = lib.mkForce false;
  networking.firewall.enable = lib.mkForce false; # no network stack to filter

  # Journald is volatile (see modules/volatile-state.nix); nothing is written
  # to disk by the system.
  services.journald.extraConfig = ''
    ForwardToSyslog=no
    ForwardToKMsg=no
  '';

  system.stateVersion = lib.mkDefault "25.11";
}
