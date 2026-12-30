#!/usr/bin/env bash
set -euo pipefail
umask 077
{
  printf 'JWT_SECRET=%s\n' "$(openssl rand -hex 32)"
  printf 'MFA_ENCRYPTION_KEY=%s\n' "$(openssl rand -base64 32)"
  printf 'DOP_ADMIN_EMAIL=admin-ci@dop.local\n'
  printf 'DOP_ADMIN_PASSWORD=%s!Aa1\n' "$(openssl rand -hex 24)"
  printf 'DB_PASSWORD=%s\n' "$(openssl rand -hex 24)"
  printf 'GRAFANA_ADMIN_PASSWORD=%s!Aa1\n' "$(openssl rand -hex 24)"
} > .env
