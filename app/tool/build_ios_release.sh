#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
app_dir="$(cd "${script_dir}/.." && pwd)"
cd "${app_dir}"
source "${script_dir}/release_public_config.sh"
load_release_public_config

: "${APPLE_BUILD_NUMBER:?APPLE_BUILD_NUMBER is required}"
if [[ ! "${APPLE_BUILD_NUMBER}" =~ ^[1-9][0-9]*$ ]]; then
  echo "APPLE_BUILD_NUMBER must be a positive integer." >&2
  exit 1
fi
if [[ ! -f ios/Flutter/Signing.local.xcconfig ]]; then
  echo "Copy ios/Flutter/Signing.local.xcconfig.example to Signing.local.xcconfig and set the Apple team and bundle ID." >&2
  exit 1
fi

# With an App Store Connect API key, Apple signs in the cloud: no Xcode account,
# registered device or local distribution certificate is needed.
api_key_id="${APPLE_API_KEY_ID:-}"
api_issuer_id="${APPLE_API_ISSUER_ID:-}"
if [[ -n "${api_key_id}${api_issuer_id}" ]]; then
  if [[ -z "${api_key_id}" || -z "${api_issuer_id}" ]]; then
    echo "Set both APPLE_API_KEY_ID and APPLE_API_ISSUER_ID, or neither." >&2
    exit 1
  fi
  if [[ ! "${api_key_id}" =~ ^[A-Za-z0-9]+$ || ! "${api_issuer_id}" =~ ^[A-Za-z0-9-]+$ ]]; then
    echo "APPLE_API_KEY_ID or APPLE_API_ISSUER_ID has an invalid format." >&2
    exit 1
  fi
  api_key_path="${HOME}/.appstoreconnect/private_keys/AuthKey_${api_key_id}.p8"
  if [[ ! -s "${api_key_path}" || ! -r "${api_key_path}" ]]; then
    echo "Missing, empty or unreadable App Store Connect API key (.p8) in ~/.appstoreconnect/private_keys/." >&2
    exit 1
  fi
  if [[ -n "${APP_LINK_HOST}" ]]; then
    echo "API key signing exports an unsigned archive and would drop Associated Domains. Unset APP_LINK_HOST or sign with an Xcode account." >&2
    exit 1
  fi
fi

dart "${script_dir}/validate_release_config.dart"

config_dir="$(mktemp -d "${TMPDIR:-/tmp}/futuremint-signing.XXXXXX")"
trap 'rm -rf "${config_dir}"' EXIT
xcodebuild -project ios/Runner.xcodeproj -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -showBuildSettings -json CODE_SIGNING_ALLOWED=NO \
  > "${config_dir}/build-settings.json"
python3 - "${config_dir}" <<'PYSETTINGS'
import json, pathlib, plistlib, re, sys
directory = pathlib.Path(sys.argv[1])
settings = [item['buildSettings'] for item in json.loads(
    (directory / 'build-settings.json').read_text()) if item.get('target') == 'Runner']
if len(settings) != 1:
    raise SystemExit('Could not identify the Runner Release target unambiguously.')
settings = settings[0]
bundle = settings.get('PRODUCT_BUNDLE_IDENTIFIER', '')
if not re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+){2,}', bundle) or bundle.endswith('.RunnerTests'):
    raise SystemExit('Signing.local.xcconfig must resolve to a valid application bundle ID.')
if bundle == 'tw.futuremint.futuremintApp':
    raise SystemExit('Set a new PRODUCT_BUNDLE_IDENTIFIER in ios/Flutter/Signing.local.xcconfig; '
                     'the original ID belongs to another App Store Connect record.')
team = settings.get('DEVELOPMENT_TEAM', '')
if not re.fullmatch(r'[A-Z0-9]{10}', team):
    raise SystemExit('Set the 10-character DEVELOPMENT_TEAM in ios/Flutter/Signing.local.xcconfig.')
if settings.get('TARGETED_DEVICE_FAMILY') != '1':
    raise SystemExit('Runner must target iPhone only (TARGETED_DEVICE_FAMILY=1).')
(directory / 'export-options.plist').write_bytes(plistlib.dumps({
    'method': 'app-store-connect', 'signingStyle': 'automatic', 'teamID': team,
    'manageAppVersionAndBuildNumber': False,
}))
PYSETTINGS
python3 "${script_dir}/check_release_readiness.py"

build_args=(ipa --release "--build-number=${APPLE_BUILD_NUMBER}")
if [[ -n "${api_key_id}" ]]; then
  build_args+=(--no-codesign)
else
  build_args+=("--export-options-plist=${config_dir}/export-options.plist")
fi
bash "${script_dir}/build_ios_clean.sh" "${build_args[@]}" "${release_dart_defines[@]}" \
  | tee "${config_dir}/build.log"
artifact_dir="$(sed -n 's/^Verified release artifact (without integration_test): //p' "${config_dir}/build.log")"
if [[ -n "${api_key_id}" ]]; then
  xcodebuild -exportArchive -archivePath "${artifact_dir}/archive/Runner.xcarchive" \
    -exportPath "${artifact_dir}/ipa" -exportOptionsPlist "${config_dir}/export-options.plist" \
    -allowProvisioningUpdates -authenticationKeyPath "${api_key_path}" \
    -authenticationKeyID "${api_key_id}" -authenticationKeyIssuerID "${api_issuer_id}"
fi

# Flutter can report success after a failed export, so check the file itself.
ipa="$(find "${artifact_dir}/ipa" -name '*.ipa' -size +0 2>/dev/null || true)"
if [[ -z "${ipa}" ]]; then
  echo "Release rejected: no signed IPA was exported." >&2
  exit 1
fi
echo "Signed IPA: ${ipa}"
