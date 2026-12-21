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
    ${pkgs.coreutils}/bin/mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"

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

    # Sparrow shows its first-run dialog only when the config carries no mode,
    # and that dialog's one question is which mode to use. This machine has no
    # network to configure, so the answer is fixed: offline. Seeding it means
    # the wallet view is the first screen, which is the only screen here that
    # does any work.
    ${pkgs.coreutils}/bin/install -d -m 700 "$HOME/.sparrow"
    if [ ! -s "$HOME/.sparrow/config" ]; then
      ( umask 077; printf '%s\n' '{"mode":"OFFLINE"}' >"$HOME/.sparrow/config" )
    fi

    # --dir pins the application home, which takes precedence over XDG
    # resolution entirely, so the config path does not depend on which
    # directories happen to exist: it is always $HOME/.sparrow/config.
    exec ${sparrowPkg}/bin/sparrow --dir "$HOME/.sparrow" "$@"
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

  # The image is a signer, not an installer, but installation-cd-minimal.nix pulls
  # in profiles/installation-device.nix and with it installer/cd-dvd/channel.nix,
  # whose default is on. That module installs nix-channel-init.service
  # ("Initialize NixOS Channel"), which unpacks the bundled nixpkgs into root's
  # channel using nix-env at sysinit. nix.enable is false here, so the CLI it
  # needs is gone and the unit fails on every boot — a red FAILED line on the
  # first screen, on a machine whose whole claim is that the screen tells the
  # truth. No channel is needed to sign a transaction.
  system.installer.channel.enable = false;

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
  #
  # mkForce here replaces NixOS's whole default set, and that default is
  # `corePackages ++ defaultPackages`. corePackages is what puts mkdir, find,
  # grep, sed, gzip, procps, util-linux and getent on the PATH the graphical
  # session inherits. Replacing it with the wallet packages alone left the
  # session unable to run `mkdir`: lightdm's session died before i3 started,
  # lightdm never signalled ready, systemd timed it out at 30s and restarted it
  # forever. The kiosk could never have started as written.
  environment.systemPackages = lib.mkForce (
    config.environment.corePackages
    ++ (with pkgs; [
      sparrowPkg
      v4l-utils
      zbar
      sessionReport
      verifyAirgap
      verifyVolatile
      usbDigest

      # Called by name from the X session scripts, not part of corePackages.
      systemd # systemctl
      dbus # dbus-update-activation-environment
      fontconfig
    ])
  );

  # With the package set trimmed, make sure fontconfig's config is still
  # generated: the session tools read it and fail with a confusing
  # 'Cannot load default config file' otherwise.
  fonts.fontconfig.enable = lib.mkForce true;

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

      # The session proves itself: once Sparrow's window maps, say so, so the
      # watchdog can tell "still opening" from "never arrived".
      for_window [class="(?i)sparrow"] exec --no-startup-id ${pkgs.coreutils}/bin/touch /run/faraday-session/up
      for_window [class="Sparrow"] fullscreen enable
    ''
  );

  # --- 4c. The last word has to be true ------------------------------------
  # The pre-flight says STARTING rather than READY, and this watchdog is what
  # earns the difference: if Sparrow's window never maps, the session is not
  # "starting", it is broken, and a black screen says nothing.
  systemd.tmpfiles.rules = [
    "d /run/faraday-session 0750 ${sessionUser} ${sessionUser} -"
  ];

  systemd.services.faraday-kiosk-watchdog = {
    description = "Report a wallet screen that never appeared";

    wantedBy = [ "multi-user.target" ];
    after = [ "display-manager.service" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };

    script = ''
      for _ in $(${pkgs.coreutils}/bin/seq 1 60); do
        if [ -e /run/faraday-session/up ]; then
          exit 0
        fi
        ${pkgs.coreutils}/bin/sleep 1
      done

      # No heartbeat. Before concluding anything, check whether the wallet is
      # actually running: if the window class simply did not match, killing the
      # session would turn a cosmetic bug into an unusable machine.
      if ${pkgs.procps}/bin/pgrep -u ${sessionUser} -f -i sparrow >/dev/null 2>&1; then
        if [ -w /dev/ttyS0 ] && [ -r /sys/class/tty/console/active ] && ${pkgs.gnugrep}/bin/grep -qw ttyS0 /sys/class/tty/console/active; then
          echo "---- kiosk watchdog: sparrow is running but no window matched 'sparrow' within 60s ----" | ${pkgs.coreutils}/bin/timeout 5 ${pkgs.coreutils}/bin/cat >/dev/ttyS0
        fi
        exit 0
      fi

      # Take the screen back from a session that never showed anything, then say
      # why, on the console, where a user can photograph it.
      ${pkgs.systemd}/bin/systemctl stop display-manager.service
      ${pkgs.coreutils}/bin/sleep 1

      {
        echo "=================================================="
        echo "  FARADAY SPARROW"
        echo ""
        echo "  The wallet screen never appeared."
        echo ""
        ${pkgs.systemd}/bin/journalctl -b -u display-manager --no-pager -n 15 2>/dev/null \
          | ${pkgs.gnused}/bin/sed 's/^/    /'
        echo ""
        echo "  Power the machine off and report this screen."
        echo "=================================================="
      } >/dev/console

      if [ -w /dev/ttyS0 ] && [ -r /sys/class/tty/console/active ] && ${pkgs.gnugrep}/bin/grep -qw ttyS0 /sys/class/tty/console/active; then
        {
          echo "---- kiosk watchdog: no wallet window after 60s ----"
          ${pkgs.systemd}/bin/journalctl -b -u display-manager --no-pager -n 40 2>/dev/null
          echo "---- end ----"
        } | ${pkgs.coreutils}/bin/timeout 5 ${pkgs.coreutils}/bin/cat >/dev/ttyS0
      fi
      exit 0
    '';
  };

  # --- 4b. A wallet screen that fails must say why -------------------------
  # The pre-flight can be all green and the session still never appear: the gates
  # check the machine, not the kiosk. A respawn loop under a single "[FAILED]"
  # line is the worst possible reporting for a device whose whole promise is that
  # its screen tells you the truth.
  systemd.services.faraday-display-failure = {
    description = "Report why the wallet screen did not start";

    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "faraday-display-failure" ''
        report() {
          echo "=================================================="
          echo "  FARADAY SPARROW"
          echo ""
          echo "  The wallet screen did not start."
          echo ""
          ${pkgs.systemd}/bin/journalctl -b -u display-manager --no-pager -n 20 2>/dev/null \
            | ${pkgs.gnused}/bin/sed 's/^/    /'
          echo ""
          echo "  Power the machine off and report this screen."
          echo "=================================================="
        }
        report >/dev/console
        [ -w /dev/ttyS0 ] && [ -r /sys/class/tty/console/active ] && ${pkgs.gnugrep}/bin/grep -qw ttyS0 /sys/class/tty/console/active && report | ${pkgs.coreutils}/bin/timeout 5 ${pkgs.coreutils}/bin/cat >/dev/ttyS0
        exit 0
      '';
    };
  };

  systemd.services.display-manager.onFailure = [ "faraday-display-failure.service" ];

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
  services.journald.settings.Journal = {
    ForwardToSyslog = "no";
    ForwardToKMsg = "no";
  };

  system.stateVersion = lib.mkDefault "25.11";
}
