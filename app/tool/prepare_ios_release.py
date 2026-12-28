#!/usr/bin/env python3
"""Create an isolated, allowlisted Flutter release app without integration_test."""
import argparse
import pathlib
import re
import shutil

HOST_PATTERN = re.compile(r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$')


def prepare(source, destination, platform, app_link_host=''):
    normalized_host = app_link_host.strip().lower()
    if normalized_host and not HOST_PATTERN.fullmatch(normalized_host):
        raise SystemExit('APP_LINK_HOST must be a bare DNS hostname.')
    destination.mkdir(parents=True, exist_ok=False)
    for name in ('lib', 'assets', platform, 'pubspec.yaml', 'pubspec.lock',
                 'analysis_options.yaml', '.metadata'):
        path = source / name
        if path.is_dir():
            shutil.copytree(path, destination / name, ignore=shutil.ignore_patterns(
                'Pods', '.symlinks', 'ephemeral', 'Flutter.framework',
                'App.framework', 'Generated.xcconfig', 'flutter_export_environment.sh',
                'GeneratedPluginRegistrant.*', 'xcuserdata', '*.xcuserstate', '*.local.xcconfig',
                '.gradle', '.kotlin', 'build', '.cxx', 'key.properties', 'local.properties',
                '*.jks', '*.keystore', '.env', '.env.*', '*.p8', '*.p12', '*.pfx', '*.pem',
                '*.key', '*.mobileprovision', 'credentials', 'secrets'))
        elif path.exists():
            shutil.copy2(path, destination / name)
    if platform == 'ios':
        signing = pathlib.Path('ios/Flutter/Signing.local.xcconfig')
        if (source / signing).is_file():
            shutil.copyfile(source / signing, destination / signing)
            (destination / signing).chmod(0o600)
        if normalized_host:
            entitlements = destination / 'ios/Runner/RunnerAssociatedDomains.entitlements'
            if not entitlements.is_file():
                raise SystemExit('Missing ios/Runner/RunnerAssociatedDomains.entitlements')
            signing_xcconfig = destination / 'ios/Flutter/Signing.xcconfig'
            existing = signing_xcconfig.read_text() if signing_xcconfig.is_file() else ''
            if existing and not existing.endswith('\n'):
                existing += '\n'
            signing_xcconfig.write_text(
                existing
                + f'APP_LINK_HOST = {normalized_host}\n'
                + 'CODE_SIGN_ENTITLEMENTS = Runner/RunnerAssociatedDomains.entitlements\n'
            )
        # CocoaPods must resolve from the regenerated plugin inventory.
        (destination / 'ios/Podfile.lock').unlink(missing_ok=True)
    manifest = destination / 'pubspec.yaml'
    content, count = re.subn(r'^  integration_test:\n    sdk: flutter\n', '',
                             manifest.read_text(), flags=re.MULTILINE)
    if count != 1:
        raise SystemExit('Expected exactly one SDK integration_test dev dependency')
    manifest.write_text(content)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=pathlib.Path)
    parser.add_argument('destination', type=pathlib.Path)
    parser.add_argument('--platform', choices=('ios', 'android'), default='ios')
    parser.add_argument('--app-link-host', default='')
    args = parser.parse_args()
    prepare(args.source.resolve(), args.destination.resolve(), args.platform, args.app_link_host)
