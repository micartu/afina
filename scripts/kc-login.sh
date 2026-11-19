#!/bin/bash

# Obtain a Keycloak access token for the AfinApp `webfrontend` client via the
# Resource Owner Password Credentials grant — handy for exercising the .NET API
# with curl without driving a browser through the NextAuth flow.
#
# Only works for confidential clients with "Direct Access Grants" enabled; the
# realm currently has users but no demo password, so reset one first:
#   ./scripts/kc-login.sh michael afina123
#
# Usage:
#   ./scripts/kc-login.sh user pass            # credentials are required
#   TOKEN=$(./scripts/kc-login.sh)             # capture for later calls
#
# Environment overrides:
#   KC_URL      base URL of Keycloak        (default http://localhost:8080)
#   KC_REALM    realm                       (default afinapp)
#   KC_CLIENT   OIDC client id              (default webfrontend)
#   KC_SECRET   client secret               (default: read from AfinApp.frontend/.env.local)
#
set -euo pipefail

KC_URL="${KC_URL:-http://localhost:8080}"
KC_REALM="${KC_REALM:-afinapp}"
KC_CLIENT="${KC_CLIENT:-webfrontend}"

if [[ $# -lt 2 ]]; then
    echo "usage: $(basename "$0") <username> <password>" >&2
    exit 2
fi

USERNAME="$1"
PASSWORD="$2"

# Fall back to the frontend's .env.local so the secret is not duplicated here.
if [[ -z "${KC_SECRET:-}" ]]; then
    env_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/AfinApp.frontend/.env.local"
    if [[ -f "$env_file" ]]; then
        KC_SECRET="$(grep -E '^KEYCLOAK_CLIENT_SECRET=' "$env_file" | tail -n1 | cut -d= -f2- | tr -d '\r"'"'")"
    fi
fi

if [[ -z "${KC_SECRET:-}" ]]; then
    echo "error: no client secret (set KC_SECRET or KEYCLOAK_CLIENT_SECRET in AfinApp.frontend/.env.local)" >&2
    exit 1
fi

token_url="${KC_URL}/realms/${KC_REALM}/protocol/openid-connect/token"

response="$(
    curl -sS -X POST "$token_url" \
        -H 'Content-Type: application/x-www-form-urlencoded' \
        --data-urlencode 'grant_type=password' \
        --data-urlencode "client_id=${KC_CLIENT}" \
        --data-urlencode "client_secret=${KC_SECRET}" \
        --data-urlencode "username=${USERNAME}" \
        --data-urlencode "password=${PASSWORD}" \
        --data-urlencode 'scope=openid email profile'
)"

if ! grep -q '"access_token"' <<<"$response"; then
    echo "error: token request failed" >&2
    # Never echo the response verbatim: it can contain credentials in details.
    grep -oE '"(error|error_description)":"[^"]*"' <<<"$response" >&2 || echo "$response" >&2
    exit 1
fi

# Print just the access token so `TOKEN=$(...)` works. Use `--verbose`-ish extras
# via KC_DEBUG=1 to see the decoded claims.
token="$(python3 -c 'import json,sys; print(json.load(sys.stdin)["access_token"])' <<<"$response")"

if [[ -n "${KC_DEBUG:-}" ]]; then
    python3 - "$token" <<'PY' >&2
import base64, json, sys
payload = sys.argv[1].split('.')[1]
payload += '=' * (-len(payload) % 4)
claims = json.loads(base64.urlsafe_b64decode(payload))
print(json.dumps({k: claims.get(k) for k in
                  ('preferred_username', 'email', 'sub', 'azp', 'aud', 'exp')}, indent=2), file=sys.stderr)
PY
fi

printf '%s\n' "$token"
