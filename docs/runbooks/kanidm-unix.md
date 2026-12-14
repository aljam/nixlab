# Kanidm SSH and shell login (kanidm-unixd)

Servers (r820, r730xd, r730) can also log you in with your Kanidm account: your SSH key comes from Kanidm and your account shows up in `getent`. It is an **extra** way in. Your local `aljam` user, its `authorized_keys`, `wheel`, sudo and the sshd hardening (key-only, no passwords, `AllowGroups`) are unchanged, so nothing here can lock you out.

- Module: `modules/features/kanidm-unix.nix`, switched on for every server by `modules/roles/server-core.nix` (`modules.features.kanidm-unix.enable`). Desktops (navi, oryx) do not get it.
- Group: only members of the Kanidm group `unix_login` can log in this way. `aljam` is a member and has Unix attributes switched on; both are declared in `modules/features/kanidm.nix` and applied on every Kanidm start.
- Names: Kanidm accounts are always `name@auth.derezzed.info` here (for example `aljam@auth.derezzed.info`). This is on purpose: it can never clash with or shadow a local user.
- sudo: Kanidm users are **not** in `wheel`, so they get no sudo ([below](#sudo)).
- If Kanidm or r820 is down, `kanidm-unixd` answers from its cache and local logins are not affected.

## One-time setup (about 5 minutes)

Do this after the deploy ([below](#deploy)). `aljam` needs working Kanidm credentials first (see [First login](sso.md#first-login-set-aljams-credentials)).

```fish
set -x KANIDM_URL https://auth.derezzed.info
kanidm login -D aljam

# 1. Unix attributes. Already switched on by Nix; this only shows them.
kanidm person posix show -D aljam aljam

# 2. A Unix password (used by PAM for console and sudo-style prompts; SSH itself stays key-only).
kanidm person posix set-password -D aljam aljam

# 3. Your SSH public key (the tag, "navi" here, is just a label).
kanidm person ssh add-publickey -D aljam aljam navi (cat ~/.ssh/id_ed25519.pub)
kanidm person ssh list-publickeys -D aljam aljam
```

`posix set` is only needed if step 1 says the person has no Unix attributes (for example if the Nix declaration was removed). The login group `unix_login` is also declared in Nix; check it with `kanidm group get unix_login`.

## Log in

```fish
ssh -l aljam@auth.derezzed.info r820
```

Or put it in `~/.ssh/config` (same source rules as before: home LAN or Tailscale only):

```
Host r820-kanidm
    HostName r820
    User aljam@auth.derezzed.info
```

The first login creates the home directory `/home/<uuid>` (with a `/home/aljam@auth.derezzed.info` link) and uses bash.

## sudo

Nothing is granted automatically, on purpose. To let Kanidm users use sudo, add an explicit rule to the host config (with a password, as the security invariants require), ideally for a dedicated group so `unix_login` stays login-only:

```nix
# kanidm.nix: groups.unix_admins.enableUnix = true; and add it to the person's groups
security.sudo.extraRules = [
  {
    groups = [ "unix_admins@auth.derezzed.info" ];
    commands = [
      {
        command = "ALL";
        options = [ "PASSWD" ];
      }
    ];
  }
];
```

The password is then the Unix password from step 2. Your local `aljam` keeps normal `wheel` sudo either way.

## Verify

On the server (after the deploy and the setup above):

```fish
systemctl status kanidm-unixd kanidm-unixd-tasks
kanidm-unix status                     # older builds: kanidm_unixd_status; should say Online
getent passwd aljam@auth.derezzed.info
getent group unix_login@auth.derezzed.info
id aljam@auth.derezzed.info            # shows the unix_login group
sudo -u kanidm-authorized-keys /run/wrappers/bin/kanidm_ssh_authorizedkeys aljam@auth.derezzed.info   # prints your key
sudo sshd -T | grep -i -E 'allowgroups|authorizedkeyscommand|passwordauthentication'
```

`getent passwd aljam` (no domain) must still show the local user. Then test the login from another machine **before** closing your current session.

## Deploy

Deploy r820 first (it hosts Kanidm and provisions the group), then the others, one at a time, keeping an SSH session open on each:

```fish
nix run .#deploy -- (git rev-parse HEAD) r820
nix run .#deploy -- (git rev-parse HEAD) r730xd
nix run .#deploy -- (git rev-parse HEAD) r730
```

The 04:00 nightly upgrade picks it up on its own once it is on the upgrade branch.

## Break-glass

Local users are untouched: log in as `aljam` with your normal key, or at the console. To switch the feature off on one host, set `modules.features.kanidm-unix.enable = lib.mkForce false;` in its configuration and deploy; `kanidm-unixd` and the extra sshd settings go away. If a Kanidm login misbehaves, `sudo systemctl stop kanidm-unixd` makes NSS and PAM skip Kanidm immediately. To clear the cache: stop `kanidm-unixd`, delete `/var/cache/kanidm-unixd/*.db` (keep `hsm-pin`), start it.

## Backups and restore

Kanidm's own online backup is already configured and is the one the restic job picks up; the group and Unix attributes are part of that database and are re-applied from Nix on every start anyway.

- `modules/features/kanidm.nix`: `server.settings.online_backup`, daily 06:00 UTC, seven versions, in `/var/lib/kanidm/backups`.
- `hosts/r820/configuration.nix`: restic job `kanidm` at 02:45 into `/var/lib/restic-backup/kanidm-repo`.

Restore (on r820): get a backup file back with the [restic restore drill](restic-restore-drill.md), then

```fish
set cfg (systemctl cat kanidm | string match -r '/nix/store/\S+-server.toml' | head -1)
sudo systemctl stop kanidm
sudo -u kanidm kanidmd database restore -c $cfg /path/to/the/backup-file.json
sudo systemctl start kanidm
```

(The backups are JSON files; use the newest one that is before the problem.) More in [sso.md](sso.md#backups-and-restore).
