# Faraday Sparrow — read-only boot media.
#
# Design intent (plan layer 1): the stick is installation media, not storage.
# The live layout already gives us a RAM root and a tmpfs store overlay
# (`config.lib.isoFileSystems` in nixpkgs' iso-image.nix); what was missing was
# enforcement and an acceptance test:
#
#   - `/iso` is explicitly remounted read-only before the session starts
#     (nixpkgs mounts it with no `ro` option, so the effective flag depends on
#     the filesystem type; do not rely on that)
#   - no writable overlay is ever placed on the stick: there is no persistence
#     partition, and none is created
#   - `faraday-verify-media` checks the live layout from inside the session
#
# Run `faraday-verify-media` and expect `FARADAY: MEDIA-OK` before treating an
# image as released.
{ config, lib, pkgs, ... }:

let
  cfg = config.faraday.immutableMedia;

  verifyMedia = pkgs.writeShellScriptBin "faraday-verify-media" ''
    ${builtins.readFile (pkgs.replaceVars ../scripts/faraday-verify-media {
      pathPkgs = lib.makeBinPath (
        with pkgs;
        [
          coreutils
          findutils
          gnugrep
          gawk
          glibc.bin # getent
          util-linux
        ]
      );
    })}
  '';
in
{
  options.faraday.immutableMedia = {
    enable = lib.mkEnableOption "read-only boot media enforcement and media self-test";

    verifyMediaPackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "The faraday-verify-media gate, for the pre-flight service.";
    };

    bootMediaMounts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "/iso" ];
      description = ''
        Mount points holding the boot medium. Each is remounted read-only before
        the graphical session starts.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    faraday.immutableMedia.verifyMediaPackage = verifyMedia;

    environment.systemPackages = [ verifyMedia ];

    systemd.services.faraday-lock-media = {
      description = "Remount the Faraday boot medium read-only";

      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      before = [ "display-manager.service" "getty@tty1.service" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };

      script = ''
        status=0
        ${lib.concatMapStringsSep "\n" (mp: ''
          if ${pkgs.util-linux}/bin/findmnt -n ${lib.escapeShellArg mp} >/dev/null 2>&1; then
            if ! ${pkgs.util-linux}/bin/mount -o remount,ro ${lib.escapeShellArg mp} 2>/dev/null; then
              echo "faraday-lock-media: could not remount ${mp} read-only" >&2
              status=1
            fi
          else
            echo "faraday-lock-media: ${mp} is not mounted" >&2
          fi
        '') cfg.bootMediaMounts}
        exit "$status"
      '';
    };
  };
}
