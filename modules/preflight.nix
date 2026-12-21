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
    # NVRAM is persistent storage, and on UEFI the OS reaches it through
    # efivarfs at /sys/firmware/efi/efivars. The storage gate reports that mount
    # as a finding and is right to: the claim covers every writable persistent
    # medium in the machine, and firmware variables are one. Closing the mount
    # is the fix; softening the gate would make CLEAN mean "clean apart from the
    # parts we excluded". Nothing in a signer needs EFI variables.
    systemd.services.faraday-close-nvram = {
      description = "Faraday: close the firmware NVRAM to the OS before the gates";

      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      before = [ "faraday-preflight.service" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };

      path = [
        pkgs.util-linux
        pkgs.coreutils
        pkgs.gnugrep
      ];

      script = ''
        set -u
        if ! grep -q efivarfs /proc/mounts; then
          echo "efivarfs is not mounted; nothing to close"
          exit 0
        fi
        # Plain umount first: a lazy one can leave the mount listed for a
        # moment, and the gate reads /proc/mounts seconds later.
        umount /sys/firmware/efi/efivars 2>/dev/null \
          || umount -l /sys/firmware/efi/efivars 2>/dev/null \
          || true
        if grep -q efivarfs /proc/mounts; then
          echo "efivarfs is still mounted; the storage gate will report it"
          exit 1
        fi
        echo "efivarfs is unmounted: the OS cannot reach the platform NVRAM"
      '';
    };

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
            # Diagnose the failure with bash builtins only. This path runs
            # when something is already wrong, so it must not depend on tools
            # that might be the very thing missing: an earlier version piped
            # through grep and sed, and when that produced no output the gate
            # went red with no visible cause at all.
            {
              shown=0
              verdict=""
              # Prefer the gate's own FAIL line over anything else it printed.
              # The reason used to be rewritten on every match, so a later
              # advice line replaced the finding and the banner quoted the
              # advice: "wanted: unavailable" instead of "/dev/nvme0n1 is
              # visible". A user reading a red banner needs the finding.
              while IFS= read -r line || [ -n "$line" ]; do
                case "$line" in
                  *FAIL*)
                    [ -n "$verdict" ] || verdict=$line
                    printf '                 %s\n' "$line"
                    shown=$((shown + 1))
                    ;;
                  *ERROR* | *unavailable* | *cannot* | *"not found"* | *"No such file"*)
                    [ -n "$verdict" ] || verdict=$line
                    printf '                 %s\n' "$line"
                    shown=$((shown + 1))
                    ;;
                esac
                [ "$shown" -ge 5 ] && break
              done <"${dir}/${c.name}.log"
              if [ -n "$verdict" ]; then
                printf '%s FAILED: %s\n' ${lib.escapeShellArg c.label} "$verdict" >"${dir}/${c.name}.reason"
              fi

              # Nothing matched: show the tail rather than nothing. A gate that
              # dies before printing a verdict is still a failure to explain.
              if [ "$shown" -eq 0 ]; then
                printf '                 no verdict line in the gate log; last lines:\n'
                tail -n 4 "${dir}/${c.name}.log" 2>/dev/null | while IFS= read -r line; do
                  printf '                 %s\n' "$line"
                done
              fi
            } >>"$report"

            # The refusal message quotes the same reason.
            if [ -s "${dir}/${c.name}.reason" ]; then
              cat "${dir}/${c.name}.reason" >>"$reasons"
            else
              printf '%s FAILED: no verdict in the gate log, see ${dir}/${c.name}.log\n' \
                ${lib.escapeShellArg c.label} >>"$reasons"
            fi
            rm -f "${dir}/${c.name}.reason"

            # A failing gate is exactly when someone needs the whole log, and a
            # sealed signer has no terminal to read it in. Mirror it to the
            # serial line so a host can capture it; the user's screen keeps the
            # verdict plus the reason, not a transcript.
        # A tty node can exist with no UART behind it, and a write to it
        # can block. A blocked write here is a unit that dies on its start
        # timeout after printing a passing verdict, so mirror only when the
        # kernel is actually using ttyS0 as a console.
            if [ -w /dev/ttyS0 ] && [ -r /sys/class/tty/console/active ] && grep -qw ttyS0 /sys/class/tty/console/active; then
              {
                echo ""
                echo "---- ${c.name}.log (last 40 lines) ----"
                tail -n 40 "${dir}/${c.name}.log" 2>/dev/null
                echo "---- end ${c.name}.log ----"
              } | timeout 5 cat >/dev/ttyS0
            fi
            status=FAILED
            # Written now, not at the end of the script: the verdict must
            # survive anything that hangs afterwards, and a blocked serial
            # write is exactly such a thing.
            echo "$status" >"$status_file"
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
          # Not READY: nothing has opened yet. The gates prove the machine is
          # sealed, not that the wallet works, and a device whose screen tells
          # the truth should not spend a word it has not earned.
          echo "  STARTING — opening the wallet" >>"$report"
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
        # faraday-hold: the session is ordered after this unit and the wallet is
        # fullscreen, so this is the only moment the three verdicts are on screen
        # without a keypress. Held long enough to read, and input is never
        # waited on, so a broken keyboard cannot stall the boot.
        sleep 8

        # Mirror to the serial line when one exists, so a QEMU host can capture
        # the verdict in a file it can actually copy from. On a laptop with no
        # serial port this is a no-op.
        if [ -w /dev/ttyS0 ] && [ -r /sys/class/tty/console/active ] && grep -qw ttyS0 /sys/class/tty/console/active; then
          timeout 5 cat "$report" >/dev/ttyS0
        fi

        # Boot continues either way; the session wrapper is what refuses to open
        # Sparrow. Failing this unit would give a user a recovery prompt they
        # cannot act on.
        exit 0
      '';
    };
  };
}
