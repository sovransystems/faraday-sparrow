# Faraday Sparrow — volatile session state.
#
# Design intent (plan layer 2): session state must be structurally RAM-backed,
# never durable. This module makes that explicit and testable:
#
#   - no swap, no resume, no suspend/hibernate (sleep writes RAM to nothing
#     useful and wakes into an unlocked session)
#   - core dumps disabled everywhere, including setuid programs
#   - journald bounded and volatile-only
#   - the session home is a dedicated tmpfs, so "Sparrow wrote a file" can
#     never mean "Sparrow wrote to a disk"
#   - kernel allocator sanitization on free (best-effort cold-boot reduction)
#
# What this module does NOT do: it does not stop a root process from mounting
# a disk, and it does not wipe live process memory. See
# PRODUCTION.md for the claim language this supports.
{ config, lib, pkgs, ... }:

let
  cfg = config.faraday.volatileState;
in
{
  options.faraday.volatileState = {
    enable = lib.mkEnableOption ''
      RAM-only session state: no swap/hibernate/suspend, no core dumps,
      volatile journald, tmpfs session home
    '';

    sessionHome = lib.mkOption {
      type = lib.types.str;
      default = "/home/signer";
      description = ''
        Path of the session user's home. It is mounted as a dedicated tmpfs so
        that application writes are RAM-backed by construction.
      '';
    };

    sessionHomeSize = lib.mkOption {
      type = lib.types.str;
      default = "512M";
      description = "Size of the tmpfs mounted at {option}`faraday.volatileState.sessionHome`.";
    };

    sessionUser = lib.mkOption {
      type = lib.types.str;
      default = "signer";
      description = "Owner of {option}`faraday.volatileState.sessionHome`.";
    };

    initOnFree = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Pass `init_on_free=1` to the kernel, so freed pages and slab objects are
        zeroed before reuse. This narrows the cold-boot window; it is not a
        guarantee (see the module header).

        This kernel command-line parameter only takes effect when the kernel is
        built with `CONFIG_INIT_ON_FREE_DEFAULT_ON` support. Run
        `scripts/check-kernel-hardening` after changing the kernel section of
        `configuration.nix`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # --- No swap, no hibernation, no suspend --------------------------------
    swapDevices = lib.mkForce [ ];

    # Ignore any hibernation image left on attached storage, and (optionally)
    # ask the kernel to zero freed memory.
    boot.kernelParams = lib.mkAfter (
      [ "noresume" ] ++ lib.optionals cfg.initOnFree [ "init_on_free=1" ]
    );

    systemd.sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
      AllowSuspendThenHibernate = "no";
      AllowHybridSleep = "no";
    };

    # Closing the lid must not pause a session with the seed in RAM.
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
      HandleLidSwitchDocked = "ignore";
      HandleSuspendKey = "ignore";
      HandleHibernateKey = "ignore";
      HandlePowerKey = "poweroff";
    };

    # --- Core dumps: off for the whole image --------------------------------
    systemd.coredump.enable = lib.mkForce false;

    # Applies to every service, and therefore to everything lightdm starts.
    systemd.settings.Manager.DefaultLimitCORE = 0;

    boot.kernel.sysctl = {
      "kernel.core_pattern" = "|/bin/false";
      "kernel.core_uses_pid" = 0;
      "fs.suid_dumpable" = 0;
      "fs.protected_fifos" = 2;
      "fs.protected_regular" = 2;
      "fs.protected_symlinks" = 1;
      "kernel.unprivileged_userns_clone" = 0;
      "dev.tty.ldisc_autoload" = 0;
    };

    # --- Session home is a dedicated tmpfs ----------------------------------
    # Declared as a mount unit, NOT as `fileSystems.${cfg.sessionHome}`.
    #
    # Live media replaces the whole `fileSystems` tree:
    #
    #   installation-cd-base.nix:
    #     fileSystems = lib.mkImageMediaOverride config.lib.isoFileSystems;
    #
    # `mkImageMediaOverride` is priority 10, so an ordinary definition of a
    # file system entry is silently discarded - no error, no warning, and the
    # session home quietly stays a plain directory on the tmpfs root. That is
    # exactly what the first production build reported:
    #   FAIL  /home/signer has no explicit filesystem
    # `systemd.mounts` is not touched by the image-media override, and nixpkgs'
    # own tmpfs handling (boot.tmp.*) uses it for the same reason.
    systemd.mounts = [
      {
        what = "tmpfs";
        where = cfg.sessionHome;
        type = "tmpfs";
        mountConfig.Options = [
          "mode=0700"
          "nosuid"
          "nodev"
          "noatime"
          "size=${cfg.sessionHomeSize}"
        ];
        wantedBy = [ "local-fs.target" ];
        before = [ "display-manager.service" "systemd-tmpfiles-setup.service" ];
      }
    ];

    # The tmpfs is mounted over the home directory, so its root is owned by
    # root. tmpfiles runs after local-fs.target, i.e. after the mount, and
    # restores ownership for the session user.
    systemd.tmpfiles.rules = [
      "d ${cfg.sessionHome} 0700 ${cfg.sessionUser} ${cfg.sessionUser} -"
    ];

    # --- Logs stay in RAM, and stay small -----------------------------------
    services.journald.settings.Journal = {
      Storage = "volatile";
      RuntimeMaxUse = "32M";
      RuntimeKeepFree = "16M";
      MaxRetentionSec = "1h";
    };
  };
}
