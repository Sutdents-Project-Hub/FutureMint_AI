#!/usr/bin/env bash
# Source this file from a store build script. The environment contains only public app metadata.
load_release_public_config() {
  local env_file="${APP_STORE_ENV_FILE:-${app_dir}/.env.appstore.local}"
  if [[ ! -f "${env_file}" ]]; then
    echo "Missing store environment file: ${env_file}" >&2
    echo "Copy .env.appstore.example to .env.appstore.local and fill the public fields." >&2
    return 1
  fi
  set -a
  # shellcheck disable=SC1090
  source "${env_file}"
  set +a
  : "${API_BASE_URL:?API_BASE_URL is required}"
  : "${PRIVACY_POLICY_URL:?PRIVACY_POLICY_URL is required}"
  : "${SUPPORT_URL:?SUPPORT_URL is required}"
  : "${SUPPORT_EMAIL:?SUPPORT_EMAIL is required}"
  : "${SERVICE_OPERATOR:?SERVICE_OPERATOR is required}"
  export APP_LINK_HOST="${APP_LINK_HOST:-}"
  export BUILD_ENV=production
  release_dart_defines=(
    "--dart-define=BUILD_ENV=production"
    "--dart-define=API_BASE_URL=${API_BASE_URL}"
    "--dart-define=PRIVACY_POLICY_URL=${PRIVACY_POLICY_URL}"
    "--dart-define=SUPPORT_URL=${SUPPORT_URL}"
    "--dart-define=SUPPORT_EMAIL=${SUPPORT_EMAIL}"
    "--dart-define=SERVICE_OPERATOR=${SERVICE_OPERATOR}"
  )
  if [[ -n "${APP_LINK_HOST}" ]]; then
    release_dart_defines+=("--dart-define=APP_LINK_HOST=${APP_LINK_HOST}")
  fi
}
