# Faraday Sparrow — explicit system teardown.
#
# Design intent (plan layers 3 and 4): closing a window is not a teardown.
# This module installs one teardown implementation and runs it from a late
# shutdown unit, so it fires on `systemctl poweroff`, `systemctl reboot`, the
# power key and logind's idle/power paths alike.
#
# Ordering note: the teardown terminates the session *by process match* rather
# than depending on unit ordering, so it works whether Sparrow was started by
# i3, by a display-manager session, or by hand. Unit ordering
# (`After=` the display manager and session) is belt-and-braces, not the
# mechanism.
{ config, lib, pkgs, ... }:

let
  cfg = config.faraday.teardown;

  teardown = pkgs.writeShellScriptBin "faraday-teardown" ''
    ${builtins.readFile (pkgs.replaceVars ../scripts/faraday-teardown {
      pathPkgs = lib.makeBinPath (
        with pkgs;
        [
          coreutils
          findutils
          gnugrep
          gawk
          glibc.bin # getent
          procps
          systemd
          util-linux
        ]
      );
    })}
  '';
in
{
  options.faraday.teardown = {
    enable = lib.mkEnableOption "explicit Sparrow/session teardown at shutdown";

    sessionUser = lib.mkOption {
      type = lib.types.str;
      default = "signer";
      description = "User whose processes and home directory are discarded at teardown.";
    };

    graceSeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 10;
      description = ''
        How long teardown waits for the session to exit after SIGTERM before
        sending SIGKILL.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.faraday-teardown = {
      description = "Faraday Sparrow volatile-state teardown";

      # Started as part of the shutdown transaction, before the shutdown target
      # is reached and before filesystems are unmounted.
      wantedBy = [ "shutdown.target" ];
      before = [ "shutdown.target" "umount.target" ];
      after = [ "display-manager.service" "systemd-user-sessions.service" ];

      unitConfig = {
        DefaultDependencies = false;
        RefuseManualStop = true;
      };

      environment = {
        FARADAY_SESSION_USER = cfg.sessionUser;
        FARADAY_TEARDOWN_GRACE = toString cfg.graceSeconds;
      };

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        TimeoutStartSec = 60;
        StandardOutput = "journal+console";
        StandardError = "journal+console";
        ExecStart = "${teardown}/bin/faraday-teardown";
      };
    };

    # The kiosk power path is logind/polkit (`systemctl poweroff` from an active
    # local session), which pulls in the teardown above. No sudo, no setuid
    # helper, no privileged script on PATH.
    #
    # A manual pre-flight run is available to root only:
    #   systemctl start faraday-teardown
  };
}
