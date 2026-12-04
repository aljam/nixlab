{
  config,
  lib,
  pkgs,
  ...
}:
let
  stickerPickerUrl = "https://stickers.derezzed.info/picker.html";
  synapseHost = "http://${config.networking.servicesBindAddress}:8008";
  botUser = "@sticker-picker-bot:${config.networking.myDomain}";
  stateDir = "/var/lib/matrix-sticker-picker";
  secretPath = config.sops.secrets.matrix-synapse-registration-shared-secret.path;
in
{
  systemd.services.matrix-sticker-picker-backfill = {
    description = "Backfill m.widgets account data for sticker picker";
    after = [ "matrix-synapse.service" ];
    wants = [ "matrix-synapse.service" ];
    wantedBy = [ "multi-user.target" ];
    path = with pkgs; [
      curl
      jq
      openssl
    ];
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "matrix-sticker-picker";
      ExecStart = pkgs.writeShellScript "sticker-picker-backfill" ''
        set -euo pipefail
        SECRET="$(tr -d '\r\n' < ${secretPath})"
        TOKEN_FILE="${stateDir}/bot-token"

        # Provision bot user idempotently via registration shared secret
        if [ ! -s "$TOKEN_FILE" ]; then
          NONCE=$(curl -sS --fail-with-body "${synapseHost}/_synapse/admin/v1/register" | jq -r .nonce)
          PASSWORD="$(openssl rand -hex 32)"
          MAC=$(printf '%s\x00%s\x00%s\x00%s' "$NONCE" "sticker-picker-bot" "$PASSWORD" "admin" \
            | openssl dgst -sha1 -hmac "$SECRET" -r | cut -d' ' -f1)
          RESP=$(curl -sS --fail-with-body -X POST "${synapseHost}/_synapse/admin/v1/register" \
            -H "Content-Type: application/json" \
            -d "{\"nonce\":\"$NONCE\",\"username\":\"sticker-picker-bot\",\"password\":\"$PASSWORD\",\"admin\":true,\"mac\":\"$MAC\"}")
          echo "$RESP" | jq -r .access_token > "$TOKEN_FILE"
          chmod 600 "$TOKEN_FILE"
        fi
        TOKEN=$(cat "$TOKEN_FILE")

        # Backfill m.widgets for all users
        USERS=$(curl -sS --fail-with-body -H "Authorization: Bearer $TOKEN" \
          "${synapseHost}/_synapse/admin/v3/users?from=0&limit=1000" | jq -r '.users[].name')
        for USER in $USERS; do
          curl -sS --fail-with-body -X PUT \
            -H "Authorization: Bearer $TOKEN" \
            -H "Content-Type: application/json" \
            -d "{\"stickerpicker\":{\"content\":{\"type\":\"m.stickerpicker\",\"url\":\"${stickerPickerUrl}\",\"name\":\"Stickerpicker\",\"creatorUserId\":\"$USER\",\"data\":{}},\"sender\":\"$USER\",\"state_key\":\"stickerpicker\",\"type\":\"m.widget\",\"id\":\"stickerpicker\"}}" \
            "${synapseHost}/_matrix/client/v3/user/$USER/account_data/m.widgets" || true
        done
      '';
    };
  };
}
