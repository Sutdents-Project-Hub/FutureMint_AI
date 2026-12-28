#!/usr/bin/env python3
"""Create an isolated, allowlisted Flutter release app without integration_test."""
import argparse
import pathlib
import re
import shutil


def prepare(source, destination, platform):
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
    args = parser.parse_args()
    prepare(args.source.resolve(), args.destination.resolve(), args.platform)
