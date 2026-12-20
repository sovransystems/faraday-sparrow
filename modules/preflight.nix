# Faraday Sparrow — boot-time pre-flight.
#
# The runtime gates (air gap, read-only boot media, volatile-only storage) exist
# as scripts, but the production image deliberately has no terminal to run them
# from. So they run before the display manager starts, print a short verdict on
# the console in words a normal user can read, and record it so the kiosk can
# refuse to open Sparrow when a gate fails.
#
# The console during boot is the product's first screen. It is not a place for
# kernel logs; it is where a person learns whether this machine is safe to use.
{ config, lib, pkgs, ... }:

let
  cfg = config.faraday.preflight;
  dir = "/run/faraday";
in
{
  options.faraday.preflight = {
    enable = lib.mkEnableOption "boot-time pre-flight gates shown to the user";

    digest = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.submodule {
          options = {
            label = lib.mkOption { type = lib.types.str; };
            command = lib.mkOption {
              type = lib.types.str;
              description = "Prints a digest on stdout; slow, so it is opt-in.";
            };
            kernelFlag = lib.mkOption {
              type = lib.types.str;
              description = "Boot command line flag that enables this line.";
            };
          };
        }
      );
      default = null;
      description = ''
        Optional content check of the boot medium. It reads the whole ISO
        region, so it runs only when the kernel command line carries the flag.
      '';
    };

    checks = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "Short identifier, used for the log file name.";
            };
            label = lib.mkOption {
              type = lib.types.str;
              description = "Words shown to the user, e.g. 'boot media'.";
            };
            ok = lib.mkOption {
              type = lib.types.str;
              description = "Verdict word on success, e.g. 'SEALED'. It has to mean something on its own.";
            };
            detail = lib.mkOption {
              type = lib.types.str;
              description = "One short clause saying what was actually checked.";
              default = "";
            };
            command = lib.mkOption {
              type = lib.types.str;
              description = "Gate command; exit 0 means pass.";
            };
          };
        }
      );
      default = [ ];
      description = "Gates run in order before the session starts.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.faraday-preflight = {
      description = "Faraday pre-flight: air gap, boot media, volatile storage";

      wantedBy = [ "multi-user.target" ];
      # After the media is locked read-only, before anything can start a session.
      after = [
        "local-fs.target"
        "faraday-lock-media.service"
      ];
      before = [ "display-manager.service" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };

      # The production image trims systemPackages hard, so nothing here may rely
      # on an inherited PATH.
      # Each gate wrapper prepends its own tools; this is only for the report.
      path = [
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.gnused
      ];

      # A failing gate must not fail the boot: the point is to show the user a
      # sentence and keep the machine reachable for a clean power-off.
      script = ''
        set -u
        report=${dir}/preflight.txt
        status_file=${dir}/preflight.status
        mkdir -p ${dir}

        status=OK

        # Colour, because a verdict should read at a glance. The console is a
        # VT and the serial line passes ANSI through, so this costs nothing.
        reasons=${dir}/preflight.reason
        : >"$reasons"

        esc=$(printf '\033')
        good="''${esc}[1;32m"
        bad="''${esc}[1;31m"
        off="''${esc}[0m"

        {
          echo "=================================================="
          echo "  FARADAY SPARROW — pre-flight"
          echo ""
        } >"$report"

        ${lib.concatMapStringsSep "\n" (c: ''
          if ${c.command} >"${dir}/${c.name}.log" 2>&1; then
            printf '  %-12s %s%-12s%s %s\n' ${lib.escapeShellArg c.label} "$good" ${lib.escapeShellArg c.ok} "$off" ${lib.escapeShellArg c.detail} >>"$report"
          else
            printf '  %-12s %s%-12s%s %s\n' ${lib.escapeShellArg c.label} "$bad" "FAILED" "$off" "${dir}/${c.name}.log" >>"$report"
            # Show the reason, not just the verdict. A red line with no cause is
            # what sent us hunting through a VM console for an hour.
            reason=$(grep -m1 -E 'FAIL|ERROR|unavailable|cannot' "${dir}/${c.name}.log" 2>/dev/null \
              | sed -e 's/^ *//' -e 's/[[:space:]]*$//' -e 's/  */ /g' | cut -c1-110)
            printf '%s FAILED: %s\n' ${lib.escapeShellArg c.label} \
              "''${reason:-see ${dir}/${c.name}.log}" >>"$reasons"
            grep -m5 -E 'FAIL|ERROR|unavailable|cannot' "${dir}/${c.name}.log" 2>/dev/null \
              | sed 's/^/                 /' >>"$report" || true
            status=FAILED
          fi
        '') cfg.checks}

        ${lib.optionalString (cfg.digest != null) ''
          # Content check, opt-in: reads the whole ISO region, so it never sits
          # in the default path. Evidence for a human to compare, not a verdict.
          if grep -qw ${lib.escapeShellArg cfg.digest.kernelFlag} /proc/cmdline 2>/dev/null; then
            digest=$(timeout 900 ${cfg.digest.command} 2>/dev/null || echo "unavailable")
            printf '  %-12s %s\n' ${lib.escapeShellArg cfg.digest.label} "$digest" >>"$report"
            echo "  (compare with: sudo sha256sum of the ISO partition on your host)" >>"$report"
          fi
        ''}
        echo "" >>"$report"
        echo "--------------------------------------------------" >>"$report"
        if [ "$status" = "OK" ]; then
          echo "  READY — starting Sparrow" >>"$report"
        else
          echo "  STOP — do not sign on this machine." >>"$report"
          echo "  Power it off and report what this screen says." >>"$report"
        fi
        echo "==================================================" >>"$report"

        echo "$status" >"$status_file"
        chmod 0644 "$report" "$status_file"

        # The user's first screen: the verdict, not the gate output. Details stay
        # in ${dir}/*.log for whoever diagnoses it later.
        cat "$report" >/dev/console

        # Mirror to the serial line when one exists, so a QEMU host can capture
        # the verdict in a file it can actually copy from. On a laptop with no
        # serial port this is a no-op.
        if [ -w /dev/ttyS0 ]; then
          cat "$report" >/dev/ttyS0
        fi

        # Boot continues either way; the session wrapper is what refuses to open
        # Sparrow. Failing this unit would give a user a recovery prompt they
        # cannot act on.
        exit 0
      '';
    };
  };
}
