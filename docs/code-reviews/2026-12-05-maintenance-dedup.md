# Code review: `MAINTENANCE.md` duplication (2026-12-05)

Revision reviewed: `ddf9afe` (`main`, "fix(opencode): disable the response-header timeout for Inkling (#975)").

Review order follows `AGENTS.md`: security first, then KISS, then DRY. One concern: `docs/MAINTENANCE.md`
restated procedures that other pages own.

## Summary

| ID | Severity | Type | Title | Status |
| --- | --- | --- | --- | --- |
| F1 | LOW | Duplicated documentation | Routine table and the sections below it say the same thing | Fixed in this PR |

## F1. LOW: Every task was written twice

- Evidence: each row of the cadence table had a section of the same name below it: update flake inputs,
  validate all hosts, review monitoring, audit SOPS recipients, check disk and certificates. Four of the five
  sections only repeated the row and linked to [`UPDATES.md`](../UPDATES.md), [`RUNBOOK.md`](../RUNBOOK.md)
  and [`SECRETS.md`](../SECRETS.md#recipient-audit). The SOPS section also repeated the "remove retired hosts and
  replaced keys" step that `SECRETS.md#recipient-audit` already lists.
- Impact: a procedure change has to be made in two places, and the copy on this page drifts first.
- Fix: keep one table with a procedure link per task. Keep the two facts that live nowhere else on the page:
  the full-host CI trigger and the certificate-expiry thresholds (14 days warning, 7 days critical, from
  `modules/features/prometheus/rules/prometheus-rules.yml`).
- The weekly "alerts" and "disk" rows now link to [`runbooks/alert-runbook-map.md`](../runbooks/alert-runbook-map.md)
  and [`runbooks/storage-capacity.md`](../runbooks/storage-capacity.md). `RUNBOOK.md#system-services` covers
  failed units only, so it is no longer used for alert review.

## Validation

- Every relative link and anchor in `docs/MAINTENANCE.md` resolves to an existing file and heading.
- No Nix file changed and no host is affected.

## Rollback

Revert the squash commit.
