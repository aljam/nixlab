# nixlab-upgrade-rollback: undo a nightly auto-upgrade that left the host unhealthy.
#
# Usage: nixlab-upgrade-rollback <command> [options]
#
#   gate       nixos-upgrade ExecCondition. Exit 1 (skip the upgrade) while the
#              tip of the upgrade branch is the revision marked bad; once the
#              branch has moved, drop the mark. Any error lets the upgrade run.
#   prepare    nixos-upgrade ExecStartPre. If every critical unit is active now,
#              record the running system as known-good. Then flag that an
#              unverified upgrade is in progress.
#   check      Verify the system produced by an upgrade (settle, then every
#              critical unit active). Healthy: it becomes known-good. Unhealthy:
#              mark its revision bad and switch back to known-good.
#                --now               skip the settle wait
#                --dry-run           report only; change nothing
#                --simulate-failure  pretend a critical unit is down
#   status     Print the recorded state.
#   clear      Drop the bad-revision mark, the in-progress flag and the last
#              check result (which also silences the alert).
#
# Only an upgrade started by nixos-upgrade.service can be rolled back: prepare
# is the only thing that sets the "upgrading" flag, and check does nothing
# without it. A manual deploy (deploy-rebuild, nixos-rebuild) never sets it.
#
# State, all under $STATE_DIR (root only):
#   known-good  store path of the last system seen healthy
#   upgrading   epoch seconds when an unverified upgrade started
#   bad-rev     git revision that was rolled back
#   last-check  "<epoch> <1 healthy|0 unhealthy>"
#
# Environment (set by modules/features/upgrade-rollback.nix): CRITICAL_UNITS
# (space separated), SETTLE_SECONDS, CHECK_TIMEOUT_SECONDS, POLL_SECONDS,
# REMOTE_URL, UPGRADE_REF, ALLOW_REBOOT, TEXTFILE. The path variables below
# can be overridden for tests.

: "${STATE_DIR:=/var/lib/nixlab-upgrade-rollback}"
: "${CURRENT_SYSTEM:=/run/current-system}"
: "${BOOTED_SYSTEM:=/run/booted-system}"
: "${SYSTEM_PROFILE:=/nix/var/nix/profiles/system}"
: "${CRITICAL_UNITS:=}"
: "${SETTLE_SECONDS:=180}"
: "${CHECK_TIMEOUT_SECONDS:=600}"
: "${POLL_SECONDS:=15}"
: "${REMOTE_URL:=https://github.com/Aljam/nixlab.git}"
: "${UPGRADE_REF:=main}"
: "${ALLOW_REBOOT:=false}"
: "${TEXTFILE:=/var/lib/node-exporter/textfile/nixlab-upgrade-rollback.prom}"
# An "upgrading" flag older than this is a leftover and is ignored.
STALE_SECONDS=86400

umask 077

log() { echo "nixlab-upgrade-rollback: $*"; }

# Write a one-line state file atomically.
put() {
  local name="$1" value="$2"
  mkdir -p "$STATE_DIR"
  printf '%s\n' "$value" >"$STATE_DIR/$name.tmp"
  mv "$STATE_DIR/$name.tmp" "$STATE_DIR/$name"
}

get() { [[ -s "$STATE_DIR/$1" ]] && head -n 1 "$STATE_DIR/$1"; }

# Publish the state for node_exporter's textfile collector. Never fatal.
write_metrics() {
  local dir tmp last_ts="" last_ok="" bad=""
  dir="$(dirname "$TEXTFILE")"
  [[ -d "$dir" ]] || return 0
  read -r last_ts last_ok < <(get last-check || true) || true
  bad="$(get bad-rev || true)"
  tmp="$(mktemp "$TEXTFILE.XXXXXX")" || return 0
  if {
    if [[ -n "$last_ts" ]]; then
      echo "# TYPE nixlab_upgrade_rollback_last_check_timestamp_seconds gauge"
      echo "nixlab_upgrade_rollback_last_check_timestamp_seconds $last_ts"
      echo "# TYPE nixlab_upgrade_rollback_last_check_healthy gauge"
      echo "nixlab_upgrade_rollback_last_check_healthy $last_ok"
    fi
    if [[ -n "$bad" ]]; then
      echo "# TYPE nixlab_upgrade_rollback_bad_revision gauge"
      echo "nixlab_upgrade_rollback_bad_revision{revision=\"$bad\"} 1"
    fi
  } >"$tmp"; then
    chmod 0644 "$tmp"
    mv "$tmp" "$TEXTFILE"
  else
    rm -f "$tmp"
  fi
  return 0
}

# Fill FAILED with the critical units that are not active.
FAILED=()
find_failed() {
  local -a units
  local unit
  FAILED=()
  read -ra units <<<"$CRITICAL_UNITS"
  for unit in "${units[@]}"; do
    systemctl is-active --quiet "$unit" || FAILED+=("$unit")
  done
}

# True when the upgrade should be skipped. Anything unexpected returns false.
gate_skips() {
  local bad main
  bad="$(get bad-rev)" || return 1
  main="$(git ls-remote "$REMOTE_URL" "refs/heads/$UPGRADE_REF" 2>/dev/null | awk -v ref="refs/heads/$UPGRADE_REF" '$2 == ref { print $1 }')" || main=""
  if [[ -z "$main" ]]; then
    log "cannot read $UPGRADE_REF from $REMOTE_URL; letting the upgrade run"
    return 1
  fi
  if [[ "$main" == "$bad" ]]; then
    log "skipping the upgrade: $UPGRADE_REF is still at $bad, which was rolled back. Run 'nixlab-upgrade-rollback clear' to retry it."
    return 0
  fi
  log "$UPGRADE_REF moved ($bad -> $main); dropping the bad-revision mark"
  rm -f "$STATE_DIR/bad-rev"
  write_metrics
  return 1
}

cmd_gate() {
  if gate_skips; then exit 1; fi
  exit 0
}

cmd_prepare() {
  local current
  current="$(readlink -f "$CURRENT_SYSTEM")"
  find_failed
  if ((${#FAILED[@]} == 0)); then
    put known-good "$current"
    log "known-good is the running system $current"
  else
    rm -f "$STATE_DIR/known-good"
    log "not healthy before the upgrade (${FAILED[*]}); no rollback target, the upgrade may be the fix"
  fi
  put upgrading "$(date +%s)"
}

# Switch back to the known-good system. The profile is moved with "--set"
# (a new generation pointing at the old system) so the boot menu default and
# the bootloader entries follow, including lanzaboote's signed entries.
rollback() {
  local bad_system="$1" known="$2" revision
  revision="$("$bad_system/sw/bin/nixos-version" --configuration-revision 2>/dev/null || true)"
  if [[ "$revision" =~ ^[0-9a-f]{40}$ ]]; then
    put bad-rev "$revision"
    log "marked $revision as bad; upgrades are skipped until $UPGRADE_REF moves"
  else
    log "the failed system has no commit revision; not marking anything"
  fi
  rm -f "$STATE_DIR/upgrading"
  write_metrics
  if [[ ! -x "$known/bin/switch-to-configuration" ]]; then
    log "known-good $known is gone from the store; cannot roll back"
    exit 1
  fi
  log "rolling back from $bad_system to $known"
  nix-env -p "$SYSTEM_PROFILE" --set "$known"
  # A separate unit: the switch may stop this one (it is absent from older
  # generations) and must not be killed with it.
  systemd-run --collect --no-ask-password --pipe --quiet --service-type=exec \
    --unit=nixlab-upgrade-rollback-switch "$known/bin/switch-to-configuration" switch
  if [[ "$ALLOW_REBOOT" == true ]] &&
    [[ "$(readlink "$BOOTED_SYSTEM"/{initrd,kernel,kernel-modules})" != "$(readlink "$known"/{initrd,kernel,kernel-modules})" ]]; then
    log "the running kernel differs from the known-good one; rebooting"
    systemctl reboot
  fi
  log "rolled back to $known"
  exit 1
}

cmd_check() {
  local now=false dry_run=false simulate=false arg
  local started known system deadline
  for arg in "$@"; do
    case "$arg" in
      --now) now=true ;;
      --dry-run) dry_run=true ;;
      --simulate-failure) simulate=true ;;
      *)
        echo "unknown option: $arg" >&2
        exit 2
        ;;
    esac
  done

  mkdir -p "$STATE_DIR"
  exec 9>"$STATE_DIR/lock"
  flock -n 9 || {
    log "another check is running"
    exit 0
  }

  started="$(get upgrading)" || {
    log "no upgrade is waiting for verification"
    exit 0
  }
  if (($(date +%s) - started > STALE_SECONDS)); then
    log "ignoring a stale upgrade flag"
    [[ "$dry_run" == true ]] || rm -f "$STATE_DIR/upgrading"
    exit 0
  fi
  known="$(get known-good || true)"
  system="$(readlink -f "$CURRENT_SYSTEM")"
  if [[ "$system" == "$known" ]]; then
    log "the upgrade did not change the running system"
    [[ "$dry_run" == true ]] || rm -f "$STATE_DIR/upgrading"
    exit 0
  fi

  [[ "$now" == true ]] || sleep "$SETTLE_SECONDS"
  deadline=$(($(date +%s) + CHECK_TIMEOUT_SECONDS))
  while :; do
    find_failed
    [[ "$simulate" == true ]] && FAILED=(simulated-failure)
    ((${#FAILED[@]} == 0)) && break
    (($(date +%s) >= deadline)) && break
    sleep "$POLL_SECONDS"
  done

  # A manual deploy or another switch during the wait takes over: hands off.
  if [[ "$(readlink -f "$CURRENT_SYSTEM")" != "$system" ]] || ! get upgrading >/dev/null; then
    log "the system changed while waiting; leaving it alone"
    exit 0
  fi

  if ((${#FAILED[@]} == 0)); then
    log "healthy: $system is the new known-good"
    [[ "$dry_run" == true ]] && exit 0
    put known-good "$system"
    put last-check "$(date +%s) 1"
    rm -f "$STATE_DIR/upgrading"
    write_metrics
    exit 0
  fi

  log "UNHEALTHY after the upgrade to $system: ${FAILED[*]}"
  log "system state: $(systemctl is-system-running || true)"
  systemctl --failed --no-legend --no-pager --plain || true
  if [[ -z "$known" ]]; then
    log "no known-good system was recorded, so there is nothing to roll back to"
    [[ "$dry_run" == true ]] || {
      put last-check "$(date +%s) 0"
      rm -f "$STATE_DIR/upgrading"
      write_metrics
    }
    exit 1
  fi
  if [[ "$dry_run" == true ]]; then
    log "dry run: would roll back to $known"
    exit 1
  fi
  put last-check "$(date +%s) 0"
  rollback "$system" "$known"
}

cmd_status() {
  local name
  for name in known-good upgrading bad-rev last-check; do
    printf '%-11s %s\n' "$name" "$(get "$name" || echo '-')"
  done
  printf '%-11s %s\n' running "$(readlink -f "$CURRENT_SYSTEM")"
  printf '%-11s %s\n' critical "$CRITICAL_UNITS"
}

cmd_clear() {
  rm -f "$STATE_DIR/bad-rev" "$STATE_DIR/upgrading" "$STATE_DIR/last-check"
  write_metrics
  log "cleared the bad-revision mark, the in-progress flag and the last check"
}

command="${1:-}"
[[ $# -eq 0 ]] || shift
case "$command" in
  gate) cmd_gate ;;
  prepare) cmd_prepare ;;
  check) cmd_check "$@" ;;
  status) cmd_status ;;
  clear) cmd_clear ;;
  *)
    echo "usage: nixlab-upgrade-rollback gate|prepare|check [--now] [--dry-run] [--simulate-failure]|status|clear" >&2
    exit 2
    ;;
esac
