"""Release staging regression checks; uses synthetic files only."""
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

PREPARE = pathlib.Path(__file__).with_name('prepare_ios_release.py')


class ReleaseStagingTests(unittest.TestCase):
    def test_keeps_runtime_source_but_excludes_secrets_and_test_plugins(self):
        with tempfile.TemporaryDirectory() as temp:
            source = pathlib.Path(temp) / 'source'
            destination = pathlib.Path(temp) / 'release'
            source.mkdir()
            fixtures = {
                'pubspec.yaml': 'dev_dependencies:\n  integration_test:\n    sdk: flutter\n',
                'pubspec.lock': 'packages: {}\n',
                'lib/main.dart': 'void main() {}',
                '.env.appstore.local': 'SYNTHETIC_SECRET=do-not-copy',
                'test/example_test.dart': 'test',
                'ios/Podfile': 'pod configuration',
                'ios/Podfile.lock': 'integration_test',
                'ios/Pods/old-plugin/file': 'stale',
                'ios/Flutter/Generated.xcconfig': 'stale-path',
                'ios/Flutter/Signing.local.xcconfig': 'DEVELOPMENT_TEAM = SYNTHETIC1',
                'ios/Flutter/Other.local.xcconfig': 'omit me',
                'ios/Runner/PrivacyInfo.xcprivacy': 'manifest',
                'ios/Runner/GeneratedPluginRegistrant.m': 'integration_test',
                'ios/Runner/Info.plist': 'runtime metadata',
            }
            for name, value in fixtures.items():
                path = source / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(value)
            subprocess.run([sys.executable, str(PREPARE), str(source), str(destination)], check=True)
            self.assertEqual((destination / 'lib/main.dart').read_text(), 'void main() {}')
            self.assertTrue((destination / 'ios/Runner/Info.plist').exists())
            self.assertTrue((destination / 'ios/Runner/PrivacyInfo.xcprivacy').exists())
            signing = destination / 'ios/Flutter/Signing.local.xcconfig'
            self.assertEqual(signing.read_text(), fixtures['ios/Flutter/Signing.local.xcconfig'])
            self.assertEqual(signing.stat().st_mode & 0o777, 0o600)
            self.assertNotIn('integration_test', (destination / 'pubspec.yaml').read_text())
            for name in ['.env.appstore.local', 'test', 'ios/Pods', 'ios/Podfile.lock',
                         'ios/Flutter/Generated.xcconfig', 'ios/Flutter/Other.local.xcconfig',
                         'ios/Runner/GeneratedPluginRegistrant.m']:
                self.assertFalse((destination / name).exists(), name)
            self.assertIn('integration_test', (source / 'pubspec.yaml').read_text())

    def test_android_stage_uses_only_runtime_sources_and_excludes_signing_secrets(self):
        with tempfile.TemporaryDirectory() as temp:
            source = pathlib.Path(temp) / 'src'
            destination = pathlib.Path(temp) / 'release'
            android = source / 'android'
            android.mkdir(parents=True)
            (source / 'pubspec.yaml').write_text('dev_dependencies:\n  integration_test:\n    sdk: flutter\n')
            (android / 'key.properties').write_text('synthetic secret')
            (android / 'upload.jks').touch()
            (android / 'settings.gradle.kts').touch()
            subprocess.run([sys.executable, str(PREPARE), str(source), str(destination),
                            '--platform', 'android'], check=True)
            self.assertTrue((destination / 'android/settings.gradle.kts').is_file())
            self.assertFalse((destination / 'android/key.properties').exists())
            self.assertFalse((destination / 'android/upload.jks').exists())
            self.assertNotIn('integration_test', (destination / 'pubspec.yaml').read_text())

    def test_ios_release_requires_a_new_bundle_id(self):
        script = PREPARE.with_name('build_ios_release.sh').read_text()
        check = script.split("<<'PYSETTINGS'\n", 1)[1].split('\nPYSETTINGS', 1)[0]

        def run(bundle):
            with tempfile.TemporaryDirectory() as temp:
                settings = {'PRODUCT_BUNDLE_IDENTIFIER': bundle, 'DEVELOPMENT_TEAM': 'SYNTHETIC1',
                            'TARGETED_DEVICE_FAMILY': '1'}
                (pathlib.Path(temp) / 'build-settings.json').write_text(
                    json.dumps([{'target': 'Runner', 'buildSettings': settings}]))
                return subprocess.run([sys.executable, '-c', check, temp], capture_output=True, text=True)

        self.assertEqual(run('com.example.student.app').returncode, 0)
        original = run('tw.futuremint.futuremintApp')
        self.assertNotEqual(original.returncode, 0)
        self.assertIn('new PRODUCT_BUNDLE_IDENTIFIER', original.stderr)


if __name__ == '__main__':
    unittest.main()
