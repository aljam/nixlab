# Flake update automation

> **Pending PR [#932](https://github.com/aljam/nixlab/pull/932).** This page is copied from that pull request and describes the workflow it proposes. On `main` today `.github/workflows/updates.yml` still authenticates with `GITHUB_TOKEN` and does not enable auto-merge, so the setup below has no effect until #932 merges. Current behaviour is in [Updates](UPDATES.md#weekly-flake-update-workflow). Repository settings marked "State on 2026-12-04" were read by the author of #932 from GitHub and are not visible from this repository. The page says the ruleset requires branches to be up to date. The ruleset read from GitHub on 2026-12-04 has `strict_required_status_checks_policy` set to false, so the "Stale branch" stall below does not apply today. Delete this note when #932 merges.

The `updates` workflow ([`.github/workflows/updates.yml`](../.github/workflows/updates.yml))
refreshes `flake.lock` every Monday at 09:00 UTC and merges the result after the
required check passes. It can also be started by hand.

Merging does not deploy. Hosts are still deployed manually; see [Updates](UPDATES.md).

## Flow

1. Check out `main` and run `nix flake update`. The command output is kept for the PR body.
2. Stop if `flake.lock` did not change.
3. Obtain a push token: a GitHub App installation token, or the `FLAKE_UPDATE_PAT` secret.
4. Commit `flake.lock` on the branch `chore/flake-update` and force-push it. The branch is
   rebuilt from `main` on every run; do not commit to it.
5. Open the pull request (or refresh the existing one) with `gh pr create` / `gh pr edit`.
6. Enable auto-merge with `gh pr merge --auto --squash`.
7. The `Security` workflow runs on the pull request. When `Evaluate Nix checks` passes,
   GitHub squash-merges it.

## Why `GITHUB_TOKEN` is not used

Two separate reasons, both observed in this repository:

- Pull-request creation is blocked. Every scheduled run from 2026-11-09 to 2026-11-30 failed
  with `GitHub Actions is not permitted to create or approve pull requests`, because the
  repository setting that allows it is off (and should stay off).
- Even where creation is allowed, [events triggered by `GITHUB_TOKEN` do not start new workflow
  runs](https://docs.github.com/en/actions/using-workflows/triggering-a-workflow). The `Security`
  workflow would never run on the update pull request, `Evaluate Nix checks` would never be
  reported, and auto-merge would wait forever.

A GitHub App token or a personal access token (PAT) avoids both. This is not a bypass of
branch protection: the pull request still needs the required check, and auto-merge only waits
for it. The token only lets the checks start.

## One-time setup

### 1. Repository settings

| Setting | Location | Required value | State on 2026-12-04 |
| --- | --- | --- | --- |
| Allow auto-merge | Settings, General, Pull Requests | On | Off. Turn it on. |
| Allow squash merging | Settings, General, Pull Requests | On | On |
| Automatically delete head branches | Settings, General, Pull Requests | On (recommended) | Off |
| Always suggest updating pull request branches | Settings, General, Pull Requests | On (recommended) | Off |
| Workflow permissions | Settings, Actions, General | Read repository contents | Read |
| Allow GitHub Actions to create and approve pull requests | Settings, Actions, General | Off | Off |

[Auto-merge must be enabled for the repository before it can be used](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/automatically-merging-a-pull-request).
Without it, the last step fails with `Auto merge is not allowed for this repository`.

### 2. Token (choose one)

#### Option A: GitHub App (recommended)

The workflow requests a short-lived installation token limited to the two permissions it needs.
The pull request author is the app, so you can still approve it yourself if reviews are ever
required. There is no personal credential and no expiry date to track.

1. Settings, Developer settings, GitHub Apps, New GitHub App.
2. Name it (for example `nixlab-flake-bot`). Homepage URL can be the repository URL.
   Uncheck Webhook, Active.
3. Repository permissions: Contents, Read and write. Pull requests, Read and write.
   Metadata, Read-only is added automatically. Leave everything else at No access.
4. Where can this GitHub App be installed: Only on this account.
5. Create the app and copy its Client ID. Generate a private key; a `.pem` file is downloaded.
6. Install App, Only select repositories, `aljam/nixlab`.
7. In the repository, Settings, Secrets and variables, Actions:
   - Variables, New repository variable: `FLAKE_BOT_CLIENT_ID` = the Client ID.
   - Secrets, New repository secret: `FLAKE_BOT_PRIVATE_KEY` = the full contents of the `.pem`
     file, including the `BEGIN` and `END` lines.
8. Delete the downloaded `.pem` file from your machine.

Rotate by generating a new private key, updating the secret, then deleting the old key in
the app settings.

#### Option B: Fine-grained PAT

Use this only if you do not want to create an app. Leave `FLAKE_BOT_CLIENT_ID` unset and the
workflow falls back to the PAT.

1. Settings, Developer settings, Personal access tokens, Fine-grained tokens, Generate new token.
2. Resource owner: `aljam`. Repository access: Only select repositories, `aljam/nixlab`.
3. Repository permissions: Contents, Read and write. Pull requests, Read and write.
   Metadata, Read-only is added automatically.
4. Set an expiration and add a reminder to renew it.
5. Add it as the repository secret `FLAKE_UPDATE_PAT`.

Trade-offs: the PAT acts as your account, so the pull request is authored by you and you
cannot approve it yourself if the ruleset ever requires an approving review. When it expires
the workflow fails at the `Require a push token` or push step.

A classic PAT also works (`public_repo`, because this repository is public) but is broader than
needed. Do not grant `workflow`; the update never touches workflow files.

### 3. First run

Run the workflow by hand without auto-merge, check the pull request and its checks, then
enable auto-merge on it from the pull request page:

```console
gh workflow run updates.yml -f auto_merge=false
gh run watch
```

Scheduled runs always enable auto-merge.

## Token permissions

| Step | API operation | Permission needed |
| --- | --- | --- |
| Push `chore/flake-update` | Git refs | Contents: write |
| `gh pr create`, `gh pr edit` | Create / update pull request | Pull requests: write |
| `gh pr merge --auto --squash` | Enable auto-merge | Pull requests: write and Contents: write |
| Always | Repository metadata | Metadata: read (automatic) |

[GitHub documents Contents: write for merge and ref updates, and Pull requests: write for
creating pull requests](https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens).
Not needed: Workflows, Actions, Administration, Secrets, Issues.

`GITHUB_TOKEN` stays at `contents: read`. It is used only to authenticate `nix` against the
GitHub API for rate limits.

## Branch protection (ruleset `Protect main`)

The existing ruleset already satisfies the automation. No ruleset change is needed.
Settings, Rules, Rulesets, `Protect main`:

| Rule | Current value | Effect on the automation |
| --- | --- | --- |
| Require status checks | `Evaluate Nix checks` (source: GitHub Actions) | This is the merge gate. The job lives in `.github/workflows/security.yml` and runs on every pull request. Renaming the job requires updating the ruleset. |
| Require branches to be up to date | On | See "Stale branch" below. |
| Require a pull request | 0 approving reviews | No approval gate exists, so none needs bypassing. |
| Require linear history | On | Merge commits are rejected, so auto-merge must use squash or rebase. The workflow uses squash. |
| Block force pushes, block deletions | On (applies to `main` only) | Not affected: the update branch is not `main`. |
| Bypass list | Empty | Nobody, including the token, bypasses the rules. Keep it that way. |
| Require signed commits | Not enabled | The bot commit is unsigned; the squash commit is created and signed by GitHub. If you enable this rule later, the push step must be replaced with an API-based commit. |

If you later require one or more approving reviews:

- With the GitHub App, approve the pull request yourself.
- With a PAT, the pull request is yours and you cannot approve it. Use the app, or add the app
  to the ruleset bypass list for pull requests only. Prefer approving.

The repository currently has no classic branch protection rule on `main`. If you move to
classic protection, the equivalents are: require status checks, require branches to be up to
date, require linear history, and Allow auto-merge.

### Stale branch

Because the ruleset requires an up-to-date branch, auto-merge stalls if another pull request
merges to `main` after the update branch is created. User-owned repositories cannot use a merge
queue. Recover with either:

```console
gh pr update-branch <number>
# or rebuild the branch from main and re-run the checks
gh workflow run updates.yml
```

Turning on "Always suggest updating pull request branches" adds an Update branch button.
Relaxing the strict rule is possible but weakens the gate for every pull request.

## Using the peter-evans action instead

`peter-evans/enable-pull-request-automerge` runs `gh pr merge --auto` with the merge method
you give it. Its default merge method is `merge`, which this repository's linear-history rule
rejects, so `squash` must be set. It is not used here because it adds a third-party action that
receives the token without doing more than the one `gh` line. To switch, replace the last step:

```yaml
      - name: Enable auto-merge
        uses: peter-evans/enable-pull-request-automerge@a660677d5469627102a1c1e11409dd063606628d # v3.0.0
        with:
          token: ${{ steps.app-token.outputs.token || secrets.FLAKE_UPDATE_PAT }}
          pull-request-number: ${{ steps.pr.outputs.number }}
          merge-method: squash
```

## Operations

- Pause updates: Actions, Updates, Disable workflow. Or disable auto-merge on the open pull
  request with `gh pr merge <number> --disable-auto`.
- Auto-merge is switched off automatically if someone without write access pushes to the head branch.
- Roll back: revert the squash commit on a new branch and open a pull request. If a host was
  already deployed, follow the rollback steps in [Updates](UPDATES.md).
- Residual risk: `Evaluate Nix checks` evaluates and runs the flake checks. It does not build every
  host closure. Host builds run on `main` after the merge (`CI`, `build-hosts`) and must pass
  before you deploy.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `GitHub Actions is not permitted to create or approve pull requests` | A step is using `GITHUB_TOKEN` to create the pull request | Use the App or PAT token for that step. Do not enable the Actions setting. |
| `No token available` | Neither `FLAKE_BOT_CLIENT_ID` + `FLAKE_BOT_PRIVATE_KEY` nor `FLAKE_UPDATE_PAT` is set | Complete step 2 above. |
| `Not Found`, or `The permissions requested are not granted to this installation`, in the app-token step | App not installed on `aljam/nixlab`, or it lacks Contents or Pull requests write | Install it on the repository and grant both permissions. Accept the permission-change request in the installation settings if you edited them after installing. |
| Push fails with 403 | PAT expired or scoped to another repository, or app lacks Contents: write | Renew or fix the token. |
| `Auto merge is not allowed for this repository` | Repository setting is off | Enable Allow auto-merge. |
| Pull request open, no checks running | The branch or pull request was created with `GITHUB_TOKEN` | Ensure the token step ran and was used by the push and PR steps. |
| `Expected - Waiting for status to be reported` on `Evaluate Nix checks` | The `Security` run was cancelled or never started | Re-run the `Security` workflow on the branch, or re-run `Updates`. |
| Auto-merge pending, "branch is out-of-date" | `main` moved after the branch was created | See "Stale branch". |
| Merge fails with a merge-commit error | Merge method is not squash or rebase | Keep `--squash`. |
