#!/usr/bin/env bash
# Faraday Sparrow — static invariants for the production profile.
#
# These are the properties a full `nix build` cannot prove and a runtime test
# should not have to discover. They are all eval-level facts about the
# configuration, checked in a single evaluation.
#
# Usage: ./tests/static-checks.sh [nixosConfiguration]   (default: faraday-prod)
#
# Exit status: 0 if every invariant holds, 1 otherwise.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

cfg=${1:-faraday-prod}
sys=".#nixosConfigurations.${cfg}"
session_home="/home/signer"

command -v jq >/dev/null 2>&1 || {
  echo "static-checks: jq is required (nix shell nixpkgs#jq)" >&2
  exit 2
}

echo "Static invariants for $cfg"
echo "=========================="

# The i3 config is a store path, so it is built (trivially) and read here
# rather than inside the evaluation: `nix eval` does not build dependencies.
i3_config=$(nix build --no-link --print-out-paths \
  "${sys}.config.services.xserver.windowManager.i3.configFile") || {
  echo "static-checks: could not build the i3 config" >&2
  exit 2
}

json=$(nix eval --json --apply 'c: {
  swapDevices = map (d: d.device) c.swapDevices;
  coredump = c.systemd.coredump.enable;
  limitCore = c.systemd.settings.Manager.DefaultLimitCORE or null;
  sleepConfig = c.systemd.sleep.extraConfig;
  logind = c.services.logind.settings.Login;
  sysctl = c.boot.kernel.sysctl;
  kernelParams = c.boot.kernelParams;

  teardownWantedBy = c.systemd.services."faraday-teardown".wantedBy or [];
  teardownBefore = c.systemd.services."faraday-teardown".before or [];
  teardownAfter = c.systemd.services."faraday-teardown".after or [];
  lockMediaWantedBy = c.systemd.services."faraday-lock-media".wantedBy or [];
  lockMediaBefore = c.systemd.services."faraday-lock-media".before or [];

  journald = c.services.journald.extraConfig;
  udevRules = c.services.udev.extraRules;
  ledger = c.hardware.ledger.enable;
  sudo = c.security.sudo.enable;
  nixEnable = c.nix.enable;
  autoLogin = c.services.xserver.displayManager.autoLogin.user;
  autoLoginEnabled = c.services.xserver.displayManager.autoLogin.enable;
  gettyAutologin = c.services.getty.autologinUser;
  blacklist = c.boot.blacklistedKernelModules;

  preflight = c.systemd.services ? "faraday-preflight";
  preflightBefore = c.systemd.services."faraday-preflight".before or [];
  preflightAfter = c.systemd.services."faraday-preflight".after or [];

  fsNames = builtins.attrNames c.fileSystems;
  homeFs = if c.fileSystems ? "/home/signer" then c.fileSystems."/home/signer" else null;
  homeMounts = map (m: { inherit (m) where type; })
    (builtins.filter (m: (m.where or "") == "/home/signer") c.systemd.mounts);
  signerHome = c.users.users.signer.home or null;
  signerPw = c.users.users.signer.initialHashedPassword or null;
  nixosPw = c.users.users.nixos.initialHashedPassword or null;
  packages = map (p: p.name) c.environment.systemPackages;
}' "${sys}.config")

n_pass=0
n_fail=0
pass() { echo "  PASS  $*"; n_pass=$((n_pass + 1)); }
fail() { echo "  FAIL  $*"; n_fail=$((n_fail + 1)); }

# jq helpers
has() { jq -e "$1" <<<"$json" >/dev/null; }

# --- storage and session state ---------------------------------------------
[ "$(jq -r '.swapDevices | length' <<<"$json")" = "0" ] \
  && pass "no swap devices" || fail "swap devices configured: $(jq -c '.swapDevices' <<<"$json")"

has '.coredump == false' \
  && pass "systemd-coredump disabled" || fail "systemd-coredump is enabled"

[ "$(jq -r '.limitCore' <<<"$json")" = "0" ] \
  && pass "DefaultLimitCORE is 0 (no core files)" || fail "DefaultLimitCORE is $(jq -r '.limitCore' <<<"$json")"

for opt in AllowSuspend AllowHibernation AllowSuspendThenHibernate AllowHybridSleep; do
  grep -q "^${opt}=no$" <<<"$(jq -r '.sleepConfig' <<<"$json")" \
    && pass "sleep: ${opt}=no" || fail "sleep: ${opt}=no missing"
done

[ "$(jq -r '.logind.HandlePowerKey' <<<"$json")" = "poweroff" ] \
  && pass "power key powers off (teardown path)" || fail "power key is $(jq -r '.logind.HandlePowerKey' <<<"$json")"

for opt in HandleLidSwitch HandleLidSwitchExternalPower HandleLidSwitchDocked HandleSuspendKey; do
  [ "$(jq -r ".logind.${opt}" <<<"$json")" = "ignore" ] \
    && pass "logind ${opt}=ignore" || fail "logind ${opt}=$(jq -r ".logind.${opt}" <<<"$json")"
done

[ "$(jq -r '.journald' <<<"$json" | grep -c 'Storage=volatile' || true)" -ge 1 ] \
  && pass "journald is volatile" || fail "journald Storage=volatile missing"

# --- RAM-backed session home ----------------------------------------------
# The home may be declared as a fileSystems entry or as a mount unit; live
# media discards the former (mkImageMediaOverride), so the mount unit is the
# path that actually works there.
fs_type=$(jq -r '.homeFs // empty | .fsType // empty' <<<"$json")
mount_type=$(jq -r '[.homeMounts[] | select(.where == "/home/signer") | .type] | first // empty' <<<"$json")
if [ "$fs_type" = "tmpfs" ] || [ "$mount_type" = "tmpfs" ]; then
  pass "$session_home is a dedicated tmpfs"
elif [ -n "$fs_type$mount_type" ]; then
  fail "$session_home is '${fs_type:-$mount_type}', expected tmpfs"
else
  fail "$session_home has no tmpfs mount (session state may be anywhere)"
fi

[ "$(jq -r '.signerHome' <<<"$json")" = "$session_home" ] \
  && pass "signer home is $session_home" || fail "signer home is $(jq -r '.signerHome' <<<"$json")"

[ "$(jq -r '.signerPw' <<<"$json")" = "!" ] \
  && pass "signer password locked" || fail "signer initialHashedPassword is $(jq -r '.signerPw' <<<"$json")"

[ "$(jq -r '.nixosPw' <<<"$json")" = "!" ] \
  && pass "nixos password locked" || fail "nixos initialHashedPassword is $(jq -r '.nixosPw' <<<"$json")"

[ "$(jq -r '.gettyAutologin' <<<"$json")" = "null" ] \
  && pass "no getty autologin" || fail "getty autologin user is $(jq -r '.gettyAutologin' <<<"$json")"

# --- teardown and media plumbing -----------------------------------------
has '.teardownWantedBy | index("shutdown.target")' \
  && pass "faraday-teardown wanted by shutdown.target" || fail "faraday-teardown not wired to shutdown.target"

has '.teardownBefore | index("shutdown.target")' \
  && pass "faraday-teardown ordered before shutdown.target" || fail "faraday-teardown not ordered before shutdown.target"

has '.lockMediaWantedBy | length > 0' \
  && pass "faraday-lock-media is enabled" || fail "faraday-lock-media is not enabled"

has '.lockMediaBefore | index("display-manager.service")' \
  && pass "media is locked read-only before the session starts" \
  || fail "faraday-lock-media not ordered before display-manager.service"

# --- access surface -------------------------------------------------------
has '.sudo == false' && pass "sudo disabled" || fail "sudo is enabled"
has '.nixEnable == false' && pass "Nix CLI/daemon disabled" || fail "nix.enable is not false"
has '.ledger == false' && pass "hardware wallet (ledger) support disabled" || fail "hardware.ledger is enabled"

[ "$(jq -r '.udevRules' <<<"$json" | grep -c 'TAG+="uaccess"' || true)" = "0" ] \
  && pass "no blanket USB uaccess rule" || fail "udev rules still grant blanket USB uaccess"

[ "$(jq -r '.udevRules' <<<"$json" | grep -c 'video' || true)" -ge 1 ] \
  && pass "camera udev rule present" || fail "camera udev rule missing"

for mod in nvme ahci; do
  has ".blacklist | index(\"$mod\")" \
    && pass "internal storage controller blacklisted: $mod" || fail "$mod not blacklisted"
done

# Audio: no SOF firmware is shipped, so an unblacklisted DSP driver can only
# fail probe and print an error at the user. See F-M14.
for mod in snd_hda_intel snd_sof_pci snd_usb_audio; do
  has ".blacklist | index(\"$mod\")" \
    && pass "audio driver blacklisted: $mod" || fail "$mod not blacklisted"
done

has '[.packages[] | select(startswith("alacritty"))] | length == 0' \
  && pass "no terminal in the image" || fail "alacritty is still installed"

if grep -q 'alacritty' "$i3_config"; then
  fail "i3 config still binds a terminal"
else
  pass "i3 config has no terminal binding"
fi

if grep -qE 'bindsym .*(kill|exit)[[:space:]]*$' "$i3_config"; then
  fail "i3 config still binds kill/exit"
else
  pass "i3 config has no kill/exit binding"
fi

if grep -q 'systemctl poweroff' "$i3_config"; then
  pass "i3 config binds a poweroff (teardown entry point)"
else
  fail "i3 config has no poweroff binding"
fi

# --- kernel-side expectations --------------------------------------------
has '.preflight' \
  && pass "air gap, media and storage gates run at boot" || fail "pre-flight service missing"
has '.preflightBefore | index("display-manager.service")' \
  && pass "pre-flight is ordered before the session can start" || fail "pre-flight not ordered before display-manager"
has '.preflightAfter | index("faraday-lock-media.service")' \
  && pass "pre-flight runs after the boot medium is locked read-only" || fail "pre-flight may run before the media is locked"

has '.kernelParams | index("noresume")' \
  && pass "noresume kernel parameter present" || fail "noresume kernel parameter missing"
has '.kernelParams | index("init_on_free=1")' \
  && pass "init_on_free=1 kernel parameter present" || fail "init_on_free=1 missing (needs CONFIG_INIT_ON_FREE_DEFAULT_ON)"

[ "$(jq -r '.sysctl["fs.suid_dumpable"]' <<<"$json")" = "0" ] \
  && pass "fs.suid_dumpable=0" || fail "fs.suid_dumpable is $(jq -r '.sysctl["fs.suid_dumpable"]' <<<"$json")"

# A wrapper built with `writeShellScriptBin "x" (someStorePath)` is one line that
# execs a non-executable file: it exits 127 forever and the gate silently never
# runs. Three gates shipped like that - the media check, the teardown and the
# session report - and it went unnoticed because none of them had ever executed.
if grep -rn -E 'writeShellScriptBin "[^"]*" \(' --include=*.nix modules profiles 2>/dev/null | grep -q .; then
  fail "a shell wrapper is given a store path instead of readFile text (it cannot execute)"
else
  pass "shell wrappers interpolate their script text with readFile"
fi

# The ISO hash is not cross-checked against prose any more: README.md and
# SECURITY_AUDIT.md point at faraday-iso.sha256 instead of quoting it, precisely
# because the hash moves with every commit and three copies cannot stay in step.

echo "=========================="
if [ "$n_fail" -eq 0 ]; then
  echo "  STATIC: OK ($n_pass checks)"
  exit 0
fi
echo "  STATIC: $n_fail FAILURE(S), $n_pass passing"
exit 1
