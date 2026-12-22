#!/bin/bash
# Da eseguire sul server, con Vault sbloccato e VAULT_TOKEN impostato.
set -euo pipefail
export VAULT_ADDR=${VAULT_ADDR:-http://127.0.0.1:8200}

vault secrets list | grep -q '^secret/' || vault secrets enable -path=secret -version=2 kv
vault auth list | grep -q '^jwt-nomad/' || vault auth enable -path=jwt-nomad jwt

vault write auth/jwt-nomad/config \
  jwks_url="http://127.0.0.1:4646/.well-known/jwks.json" \
  jwt_supported_algs="RS256,EdDSA" \
  default_role="nomad-workloads"

ACC=$(vault auth list -format=json | python3 -c 'import sys,json; print(json.load(sys.stdin)["jwt-nomad/"]["accessor"])')
BASE="secret/data/{{identity.entity.aliases.$ACC.metadata.nomad_namespace}}/{{identity.entity.aliases.$ACC.metadata.nomad_job_id}}"

vault policy write nomad-workloads - <<EOF
path "$BASE" { capabilities = ["read"] }
path "$BASE/*" { capabilities = ["read"] }
EOF

vault write auth/jwt-nomad/role/nomad-workloads - <<EOF
{
  "role_type": "jwt",
  "bound_audiences": ["vault.io"],
  "user_claim": "/nomad_job_id",
  "user_claim_json_pointer": true,
  "claim_mappings": {
    "nomad_namespace": "nomad_namespace",
    "nomad_job_id": "nomad_job_id",
    "nomad_task": "nomad_task"
  },
  "token_type": "service",
  "token_policies": ["nomad-workloads"],
  "token_period": "30m",
  "token_explicit_max_ttl": 0
}
EOF
