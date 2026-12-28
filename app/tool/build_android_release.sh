#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app_dir="$(cd "${script_dir}/.." && pwd)"
cd "${app_dir}"
source "${script_dir}/release_public_config.sh"
load_release_public_config

dart "${script_dir}/validate_release_config.dart"

stage_root="$(mktemp -d "${TMPDIR:-/tmp}/futuremint-android.XXXXXX")"
trap 'rm -rf "${stage_root}"' EXIT
python3 "${script_dir}/check_release_readiness.py" --platform android \
  --android-signing-file "${app_dir}/android/key.properties"

# Retain a single local signing file, including relative keystore paths.
export FUTUREMINT_ANDROID_SIGNING_FILE="${app_dir}/android/key.properties"
python3 "${script_dir}/prepare_ios_release.py" "${app_dir}" "${stage_root}/app" --platform android
cd "${stage_root}/app"
flutter pub get

flutter build appbundle --release --build-number="${ANDROID_BUILD_NUMBER}" \
  "${release_dart_defines[@]}"

artifact_dir="${app_dir}/build/release-android/$(basename "${stage_root}")"
mkdir -p "${artifact_dir}"
cp build/app/outputs/bundle/release/app-release.aab "${artifact_dir}/futuremint-ai.aab"
echo "Google Play AAB: ${artifact_dir}/futuremint-ai.aab"
