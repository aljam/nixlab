#!/usr/bin/env bash
# Behaviour tests for modules/features/upgrade-rollback.sh with stubbed
# systemctl, systemd-run, nix-env, git and sleep. Nothing here touches a real
# system: "systems" are directories, "current-system" is a symlink to one.
#
# Environment: SCRIPT (path of upgrade-rollback.sh).
set -euo pipefail

root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
export PATH="$root/bin:$PATH"
mkdir -p "$root/bin"

# --- stubs ---------------------------------------------------------------
cat >"$root/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
echo "systemctl $*" >>"$ROOT/calls"
case "$1" in
  is-active)
    ! grep -qxF "$3" "$ROOT/down" 2>/dev/null
    ;;
  is-system-running) echo degraded; exit 1 ;;
  --failed) cat "$ROOT/down" 2>/dev/null || true ;;
  reboot) ;;
esac
EOF
cat >"$root/bin/systemd-run" <<'EOF'
#!/usr/bin/env bash
echo "systemd-run $*" >>"$ROOT/calls"
while [[ "$1" != /* ]]; do shift; done
exec "$@"
EOF
cat >"$root/bin/nix-env" <<'EOF'
#!/usr/bin/env bash
echo "nix-env $*" >>"$ROOT/calls"
ln -sfn "$4" "$ROOT/profile"
EOF
cat >"$root/bin/git" <<'EOF'
#!/usr/bin/env bash
[[ "$MAIN_REV" != fail ]] || exit 128
printf '%s\trefs/heads/main\n%s\trefs/heads/other\n' "$MAIN_REV" "ffffffffffffffffffffffffffffffffffffffff"
EOF
cat >"$root/bin/sleep" <<'EOF'
#!/usr/bin/env bash
echo "sleep $*" >>"$ROOT/calls"
if [[ -x "$ROOT/on-sleep" ]]; then "$ROOT/on-sleep"; fi
EOF
# The build sandbox has no /usr/bin/env.
sed -i "1s|.*|#!$BASH|" "$root"/bin/*
chmod +x "$root"/bin/*
export ROOT="$root"

# --- helpers -------------------------------------------------------------
rev_a=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
rev_b=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
rev_c=cccccccccccccccccccccccccccccccccccccccc
rev_d=dddddddddddddddddddddddddddddddddddddddd

mksystem() { # name revision kernel
  local dir="$root/store/$1"
  mkdir -p "$dir/bin" "$dir/sw/bin"
  printf '#!%s\necho "switch-to-configuration %s $*" >>"$ROOT/calls"\n' "$BASH" "$1" >"$dir/bin/switch-to-configuration"
  printf '#!%s\necho "%s"\n' "$BASH" "$2" >"$dir/sw/bin/nixos-version"
  chmod +x "$dir/bin/switch-to-configuration" "$dir/sw/bin/nixos-version"
  ln -sfn "/kernel-$3" "$dir/kernel"
  ln -sfn "/initrd-$3" "$dir/initrd"
  ln -sfn "/modules-$3" "$dir/kernel-modules"
}
mksystem A "$rev_a" 1
mksystem B "$rev_b" 1
mksystem C "$rev_c" 1
mksystem D "$rev_d" 1
mksystem K2 "$rev_c" 2

export STATE_DIR="$root/state"
export CURRENT_SYSTEM="$root/current"
export BOOTED_SYSTEM="$root/booted"
export SYSTEM_PROFILE="$root/profile"
export TEXTFILE="$root/textfile/nixlab-upgrade-rollback.prom"
export CRITICAL_UNITS="sshd.service postgresql.service"
export SETTLE_SECONDS=1 CHECK_TIMEOUT_SECONDS=0 POLL_SECONDS=1
export REMOTE_URL=unused UPGRADE_REF=main ALLOW_REBOOT=false
mkdir -p "$root/textfile"

tool() { bash "$SCRIPT" "$@"; }
use() { ln -sfn "$root/store/$1" "$CURRENT_SYSTEM"; }
reset() {
  rm -rf "$STATE_DIR" "$root/calls" "$root/down" "$root/on-sleep" "$root/profile" "$TEXTFILE"
  : >"$root/calls"
  use B
  ln -sfn "$root/store/B" "$BOOTED_SYSTEM"
  export MAIN_REV="$rev_c"
  export ALLOW_REBOOT=false
}
fail() { echo "FAIL: $*" >&2; echo "--- calls"; cat "$root/calls"; echo "--- state"; tool status || true; exit 1; }
expect_rc() { # expected command...
  local want="$1" rc=0
  shift
  "$@" >"$root/out" 2>&1 || rc=$?
  [[ "$rc" == "$want" ]] || { cat "$root/out"; fail "expected exit $want, got $rc from: $*"; }
}
called() { grep -qF -- "$1" "$root/calls"; }
not_called() { ! called "$1"; }
state() { cat "$STATE_DIR/$1" 2>/dev/null || true; }

# --- 1. healthy upgrade becomes known-good -------------------------------
reset
expect_rc 0 tool prepare
[[ "$(state known-good)" == "$root/store/B" ]] || fail "prepare did not record B"
[[ -n "$(state upgrading)" ]] || fail "prepare did not flag the upgrade"
use C
expect_rc 0 tool check
[[ "$(state known-good)" == "$root/store/C" ]] || fail "healthy upgrade not promoted"
[[ ! -e "$STATE_DIR/upgrading" ]] || fail "flag not cleared"
called "sleep 1" || fail "settle wait skipped"
not_called nix-env || fail "healthy upgrade touched the profile"
grep -q '^nixlab_upgrade_rollback_last_check_healthy 1$' "$TEXTFILE" || fail "healthy metric"
echo "ok 1 healthy upgrade"

# --- 2. unhealthy upgrade rolls back and marks the revision --------------
reset
expect_rc 0 tool prepare
use C
echo postgresql.service >"$root/down"
expect_rc 1 tool check --now
called "nix-env -p $root/profile --set $root/store/B" || fail "profile not moved back"
called "switch-to-configuration B switch" || fail "did not switch to B"
called "systemd-run" || fail "switch not run in its own unit"
[[ "$(state bad-rev)" == "$rev_c" ]] || fail "bad revision not recorded"
[[ ! -e "$STATE_DIR/upgrading" ]] || fail "flag not cleared after rollback"
grep -q "^nixlab_upgrade_rollback_bad_revision{revision=\"$rev_c\"} 1$" "$TEXTFILE" || fail "bad revision metric"
grep -q '^nixlab_upgrade_rollback_last_check_healthy 0$' "$TEXTFILE" || fail "unhealthy metric"
not_called "systemctl reboot" || fail "rebooted with allowReboot off"
echo "ok 2 rollback"

# --- 3. the gate skips the bad revision until main moves -----------------
MAIN_REV="$rev_c" expect_rc 1 tool gate
[[ "$(state bad-rev)" == "$rev_c" ]] || fail "gate dropped the mark too early"
MAIN_REV=fail expect_rc 0 tool gate
[[ "$(state bad-rev)" == "$rev_c" ]] || fail "gate dropped the mark on a network error"
MAIN_REV="$rev_d" expect_rc 0 tool gate
[[ ! -e "$STATE_DIR/bad-rev" ]] || fail "gate kept the mark after main moved"
! grep -q bad_revision "$TEXTFILE" || fail "metric kept after main moved"
echo "ok 3 gate"

# --- 4. a manual deploy (no flag) is never rolled back -------------------
reset
use C
echo postgresql.service >"$root/down"
expect_rc 0 tool check --now
not_called nix-env || fail "rolled back without an upgrade flag"
echo "ok 4 manual deploy untouched"

# --- 5. a switch during the settle wait takes over -----------------------
reset
expect_rc 0 tool prepare
use C
echo postgresql.service >"$root/down"
printf '#!%s\nln -sfn "%s" "%s"\n' "$BASH" "$root/store/D" "$CURRENT_SYSTEM" >"$root/on-sleep"
chmod +x "$root/on-sleep"
expect_rc 0 tool check
not_called nix-env || fail "rolled back a system that changed during the wait"
[[ ! -e "$STATE_DIR/bad-rev" ]] || fail "marked a revision it did not verify"
echo "ok 5 concurrent switch"

# --- 6. no known-good (unhealthy before the upgrade): alert, no rollback -
reset
echo sshd.service >"$root/down"
expect_rc 0 tool prepare
[[ ! -e "$STATE_DIR/known-good" ]] || fail "recorded an unhealthy system as known-good"
use C
expect_rc 1 tool check --now
not_called nix-env || fail "rolled back without a target"
[[ ! -e "$STATE_DIR/bad-rev" ]] || fail "marked a revision with no rollback target"
echo "ok 6 no rollback target"

# --- 7. dry run and simulated failure ------------------------------------
reset
expect_rc 0 tool prepare
use C
expect_rc 1 tool check --now --dry-run --simulate-failure
grep -q "would roll back to $root/store/B" "$root/out" || fail "dry run did not say what it would do"
not_called nix-env || fail "dry run changed the profile"
[[ -n "$(state upgrading)" && ! -e "$STATE_DIR/bad-rev" ]] || fail "dry run changed state"
expect_rc 1 tool check --now --simulate-failure
called "nix-env -p $root/profile --set $root/store/B" || fail "simulated failure did not roll back"
echo "ok 7 dry run and simulation"

# --- 8. stale flag, nothing changed, clear --------------------------------
reset
mkdir -p "$STATE_DIR"
echo 1 >"$STATE_DIR/upgrading"
echo "$root/store/B" >"$STATE_DIR/known-good"
use C
echo postgresql.service >"$root/down"
expect_rc 0 tool check --now
not_called nix-env || fail "acted on a stale flag"
rm -f "$root/down"
expect_rc 0 tool prepare
use B
expect_rc 0 tool check --now
[[ ! -e "$STATE_DIR/upgrading" ]] || fail "unchanged system left the flag set"
echo "$rev_c" >"$STATE_DIR/bad-rev"
echo "1 0" >"$STATE_DIR/last-check"
expect_rc 0 tool clear
[[ ! -e "$STATE_DIR/bad-rev" ]] || fail "clear kept the mark"
! grep -q . "$TEXTFILE" || fail "clear kept the metrics"
echo "ok 8 stale, unchanged, clear"

# --- 9. reboot only when allowed and the kernel differs -------------------
reset
export ALLOW_REBOOT=true
expect_rc 0 tool prepare
use K2
ln -sfn "$root/store/K2" "$BOOTED_SYSTEM"
echo postgresql.service >"$root/down"
expect_rc 1 tool check --now
called "systemctl reboot" || fail "did not reboot into the known-good kernel"
reset
export ALLOW_REBOOT=true
expect_rc 0 tool prepare
use C
echo postgresql.service >"$root/down"
expect_rc 1 tool check --now
not_called "systemctl reboot" || fail "rebooted although the kernel is unchanged"
echo "ok 9 reboot"

# --- 10. bad usage ---------------------------------------------------------
expect_rc 2 tool nonsense
expect_rc 2 tool check --bogus
echo "ok 10 usage"
