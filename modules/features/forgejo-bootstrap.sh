# Idempotent setup for Forgejo, run as the forgejo user after forgejo.service.
#
# 1. Make sure the admin user exists and its password matches the sops secret.
# 2. Make sure the GitHub pull mirror exists and has the configured interval.
# 3. If a runner secret credential is present (forgejo-runner.nix), turn on
#    Actions for the mirror and register the runner for it.
# 4. If an OIDC client secret credential is present (kanidmUrl), make sure the
#    "kanidm" login source exists and matches it.
#
# The password is read from $CREDENTIALS_DIRECTORY and only ever travels in an
# HTTP header read from a file, never in argv or the environment.
#
# Environment: FORGEJO_URL, FORGEJO_ADMIN_USER, FORGEJO_ADMIN_EMAIL,
# MIRROR_SOURCE, MIRROR_NAME, MIRROR_INTERVAL (set by the systemd unit), and
# RUNNER_NAME, RUNNER_UUID when a runner is configured, OIDC_DISCOVERY_URL
# when Kanidm sign-in is configured.

umask 077

admin="$FORGEJO_ADMIN_USER"
base="$FORGEJO_URL"
auth_header="$RUNTIME_DIRECTORY/basic-auth.header"
token_header="$RUNTIME_DIRECTORY/token.header"
token_name=""

password="$(tr -d '\r\n' < "$CREDENTIALS_DIRECTORY/admin-password")"
if [ -z "$password" ]; then
  echo "forgejo-admin-password is empty. Add it to secrets/forgejo.yaml with sops." >&2
  exit 1
fi
printf 'Authorization: Basic %s\n' "$(printf '%s:%s' "$admin" "$password" | base64 -w0)" > "$auth_header"
unset password

api() {
  curl --silent --show-error --fail-with-body --max-time 600 "$@"
}

# Remove the temporary token even when a later step fails. This needs the
# password to work, so it does nothing if the password was never set.
cleanup() {
  if [ -n "$token_name" ]; then
    curl --silent --max-time 30 --request DELETE --header "@$auth_header" \
      "$base/api/v1/users/$admin/tokens/$token_name" --output /dev/null || true
  fi
}
trap cleanup EXIT

echo "Waiting for Forgejo at $base"
curl --silent --fail --output /dev/null --retry 30 --retry-delay 2 --retry-connrefused \
  "$base/api/healthz"

# --- Admin user -------------------------------------------------------------

auth_status() {
  curl --silent --output /dev/null --write-out '%{http_code}' --max-time 30 \
    --header "@$auth_header" "$base/api/v1/user" || true
}

if [ "$(auth_status)" = "200" ]; then
  echo "Admin user $admin already works with the sops password."
else
  if ! forgejo admin user list --admin | awk 'NR > 1 { print $2 }' | grep -qxF "$admin"; then
    echo "Creating admin user $admin"
    # The real password is set below through the API, so nothing secret is in
    # argv. The throwaway random password the command prints is discarded.
    forgejo admin user create --admin --username "$admin" --email "$FORGEJO_ADMIN_EMAIL" \
      --random-password --must-change-password=false > /dev/null
  fi

  echo "Setting the password of $admin from sops"
  token_name="bootstrap-$(date +%s)"
  token="$(forgejo admin user generate-access-token --username "$admin" \
    --token-name "$token_name" --scopes all --raw)"
  printf 'Authorization: token %s\n' "$token" > "$token_header"
  unset token

  jq -n --arg user "$admin" --rawfile password "$CREDENTIALS_DIRECTORY/admin-password" \
    '{login_name: $user, source_id: 0, password: ($password | rtrimstr("\n")), must_change_password: false}' |
    api --request PATCH --header "@$token_header" --header 'Content-Type: application/json' \
      --data @- --output /dev/null "$base/api/v1/admin/users/$admin"

  if [ "$(auth_status)" != "200" ]; then
    echo "The sops password does not authenticate as $admin" >&2
    exit 1
  fi
fi

# --- Pull mirror ------------------------------------------------------------

repo_url="$base/api/v1/repos/$admin/$MIRROR_NAME"
status="$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 30 \
  --header "@$auth_header" "$repo_url" || true)"

case "$status" in
  200)
    echo "Mirror $admin/$MIRROR_NAME exists; making sure its interval is $MIRROR_INTERVAL"
    jq -n --arg interval "$MIRROR_INTERVAL" '{mirror_interval: $interval}' |
      api --request PATCH --header "@$auth_header" --header 'Content-Type: application/json' \
        --data @- --output /dev/null "$repo_url"
    ;;
  404)
    echo "Creating pull mirror of $MIRROR_SOURCE (initial clone may take a minute)"
    jq -n --arg source "$MIRROR_SOURCE" --arg name "$MIRROR_NAME" --arg owner "$admin" \
      --arg interval "$MIRROR_INTERVAL" \
      '{clone_addr: $source, service: "git", repo_name: $name, repo_owner: $owner, mirror: true,
        mirror_interval: $interval, private: true, description: "Automatic mirror of GitHub"}' |
      api --request POST --header "@$auth_header" --header 'Content-Type: application/json' \
        --data @- --output /dev/null "$base/api/v1/repos/migrate"
    ;;
  *)
    echo "Unexpected HTTP status $status while looking up $admin/$MIRROR_NAME" >&2
    exit 1
    ;;
esac

# --- Actions runner ---------------------------------------------------------

# Pull mirrors are created without the Actions unit, so switch it on. The
# runner secret goes to the register command on stdin, never into argv. The
# command is idempotent and prints the runner's UUID, which is the hex of the
# first 16 characters of the secret and must match what the runner is given.
if [ -e "$CREDENTIALS_DIRECTORY/runner-secret" ]; then
  echo "Making sure Actions is enabled on $admin/$MIRROR_NAME"
  jq -n '{has_actions: true}' |
    api --request PATCH --header "@$auth_header" --header 'Content-Type: application/json' \
      --data @- --output /dev/null "$repo_url"

  echo "Registering runner $RUNNER_NAME for $admin/$MIRROR_NAME"
  uuid="$(tr -d '\r\n' < "$CREDENTIALS_DIRECTORY/runner-secret" |
    forgejo forgejo-cli actions register --secret-stdin --scope "$admin/$MIRROR_NAME" \
      --name "$RUNNER_NAME" --keep-labels |
    grep -Eo '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' | tail -n 1)"
  if [ "$uuid" != "$RUNNER_UUID" ]; then
    echo "The runner secret does not start with the identifier that forgejo-runner.nix expects (docs/runbooks/forgejo.md)." >&2
    exit 1
  fi
fi

# --- Kanidm login source ----------------------------------------------------

# "forgejo admin auth" only takes the client secret in argv, so the source is
# only written when it is missing or the secret or URL changed (a hash of them
# is kept in the state directory). The name "kanidm" is part of the redirect
# URL that kanidm.nix allows.
if [ -e "$CREDENTIALS_DIRECTORY/oidc-client-secret" ]; then
  secret="$(tr -d '\r\n' < "$CREDENTIALS_DIRECTORY/oidc-client-secret")"
  if [ -z "$secret" ]; then
    echo "kanidm-forgejo-client-secret is empty. Add it to secrets/kanidm.yaml with sops." >&2
    exit 1
  fi
  marker="$FORGEJO_WORK_DIR/.bootstrap-oidc.sha256"
  want="$(printf '%s\n' "$secret" "$OIDC_DISCOVERY_URL" | sha256sum | cut -d' ' -f1)"
  id="$(forgejo admin auth list | awk '$2 == "kanidm" { print $1 }')"

  if [ -n "$id" ] && [ "$(cat "$marker" 2>/dev/null || true)" = "$want" ]; then
    echo "Login source kanidm is up to date."
  else
    set -- --name kanidm --provider openidConnect --key forgejo --secret "$secret" \
      --auto-discover-url "$OIDC_DISCOVERY_URL" --scopes email --scopes profile
    if [ -n "$id" ]; then
      echo "Updating login source kanidm"
      forgejo admin auth update-oauth --id "$id" "$@"
    else
      echo "Adding login source kanidm"
      forgejo admin auth add-oauth "$@"
    fi
    printf '%s\n' "$want" > "$marker"
  fi
  unset secret
fi

echo "Done."
