import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]


class RunnerLifecycleTest(unittest.TestCase):
    def test_compose_explicitly_uses_term_for_shutdown(self):
        self.assertIn("stop_signal: SIGTERM", (ROOT / "compose.yaml").read_text())

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)
        self.log = self.path / "requests"
        curl = self.path / "curl"
        curl.write_text("""#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
method = args[args.index('-X') + 1] if '-X' in args else 'GET'
base = 'https://api.bitbucket.org/2.0/workspaces/workspace'
expected = base if method == 'GET' else base + '/pipelines-config/runners'
if method == 'DELETE':
    expected += '/{12345678-1234-1234-1234-123456789abc}'
if args[-1] != expected or 'Authorization: Bearer management-secret' not in args:
    sys.exit(22)
if method == 'DELETE' and ('--globoff' not in args or not args[-1].endswith('/{12345678-1234-1234-1234-123456789abc}')):
    sys.exit(22)
if method == 'POST' and json.loads(args[args.index('--data') + 1]) != {'name': os.environ.get('RUNNER_NAME') or 'ec2', 'labels': json.loads(os.environ.get('TEST_EXPECTED_LABELS', '["aws", "ec2"]'))}:
    sys.exit(22)
with open(os.environ['TEST_LOG'], 'a') as log:
    log.write(method + '\\n')
if method == 'GET':
    print(json.dumps({'uuid': '{account}'}))
elif method == 'POST':
    if os.environ.get('FAIL_DEBUG_POST'):
        print('invalid response' if os.environ.get('NON_JSON') else '{"error": {"message": "invalid runner name"}}')
        print('400')
        sys.exit(0)
    if os.environ.get('FAIL_POST'):
        print('{"error": "management-secret secret-value"}')
        print('400')
        sys.exit(0)
    data = {'uuid': '{12345678-1234-1234-1234-123456789abc}', 'oauth_client': {'id': 'id'}}
    if not os.environ.get('MISSING_SECRET'):
        data['oauth_client']['secret'] = 'secret-value'
    print(json.dumps(data))
print('200')
""")
        curl.chmod(0o755)
        self.aws_log = self.path / "aws-args"
        aws = self.path / "aws"
        aws.write_text('''#!/usr/bin/env python3
import json, os, sys
with open(os.environ['TEST_AWS_LOG'], 'a') as log:
    log.write(json.dumps(sys.argv[1:]) + '\\n')
if os.environ.get('TEST_AWS_FAIL'):
    print('aws-error-sensitive-marker', file=sys.stderr)
    sys.exit(42)
print(os.environ.get('TEST_AWS_RESPONSE', '{"SecretString": "management-secret"}'))
''')
        aws.chmod(0o755)
        entrypoint = self.path / "entrypoint.sh"
        entrypoint.write_text("#!/bin/bash\n[[ $ACCOUNT_UUID == '{account}' ]] || exit 1\ntrap 'exit 0' TERM\nprintf '%s' \"$RUNNER_UUID\" > \"$TEST_READY\"\nwhile :; do sleep 0.1; done\n")
        entrypoint.chmod(0o755)
        script = (ROOT / "start.sh").read_text().replace(
            "cd /opt/atlassian/pipelines/runner", f"cd '{self.path}'"
        )
        self.script = self.path / "start.sh"
        self.script.write_text(script)
        self.env = dict(os.environ, PATH=f"{self.path}:{os.environ['PATH']}",
                        WORKSPACE="workspace", ACCESS_TOKEN="management-secret",
                        TEST_LOG=str(self.log), TEST_READY=str(self.path / "ready"),
                        TEST_AWS_LOG=str(self.aws_log))
        self.env.pop("RUNNER_LABELS", None)
        for name in ("SECRET_ID", "AWS_REGION", "TEST_AWS_FAIL", "TEST_AWS_RESPONSE"):
            self.env.pop(name, None)

    def run_script(self, **env):
        return subprocess.run(["bash", str(self.script)], env=dict(self.env, **env),
                              capture_output=True, text=True, timeout=10)

    def test_registration_failure_does_not_delete(self):
        result = self.run_script(FAIL_POST="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST"])
        self.assertIn("register runner", result.stderr)
        self.assertIn("400", result.stderr)
        self.assertNotIn("management-secret", result.stdout + result.stderr)

    def test_requires_token_even_with_legacy_credentials(self):
        result = self.run_script(ACCESS_TOKEN="", ACESS_TOKEN="legacy-token", AUTH_TOKEN="legacy-token", AUTH_USER="user", AUTH_PWD="password")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.log.exists())
        self.assertIn("ACCESS_TOKEN", result.stderr)

    def test_fetches_token_from_secrets_manager(self):
        result = self.run_script(ACCESS_TOKEN="", SECRET_ID="secret/id", AWS_REGION="us-east-1",
                                 MISSING_SECRET="1")
        self.assertEqual(json.loads(self.aws_log.read_text()),
                         ["secretsmanager", "get-secret-value", "--region", "us-east-1",
                          "--secret-id", "secret/id", "--output", "json"])
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"], result.stderr)
        self.assertNotIn("management-secret", result.stdout + result.stderr)

    def test_direct_token_takes_precedence_over_secrets_manager(self):
        result = self.run_script(SECRET_ID="secret/id", AWS_REGION="us-east-1",
                                 TEST_AWS_FAIL="1", MISSING_SECRET="1")
        self.assertFalse(self.aws_log.exists())
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"], result.stderr)
        self.assertNotIn("management-secret", result.stdout + result.stderr)

    def test_missing_aws_configuration_fails_before_requests(self):
        for secret_id, region in (("", "us-east-1"), ("secret/id", ""), ("", "")):
            with self.subTest(secret_id=secret_id, region=region):
                result = self.run_script(ACCESS_TOKEN="", SECRET_ID=secret_id, AWS_REGION=region)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(self.aws_log.exists())
                self.assertFalse(self.log.exists())

    def test_aws_failure_does_not_expose_error_or_make_requests(self):
        result = self.run_script(ACCESS_TOKEN="", SECRET_ID="secret/id", AWS_REGION="us-east-1",
                                 TEST_AWS_FAIL="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(self.aws_log.exists())
        self.assertFalse(self.log.exists())
        self.assertNotIn("aws-error-sensitive-marker", result.stdout + result.stderr)

    def test_invalid_aws_secret_responses_fail_before_requests(self):
        responses = ('{}', '{"SecretString": ""}', '{"SecretString": " "}',
                     '{"SecretString": "sensitive marker"}',
                     '{"SecretString": "sensitive\\nmarker"}',
                     '{"SecretString": null}', '{"SecretString": 123}',
                     '{"SecretBinary": "c2Vuc2l0aXZl"}', 'malformed-sensitive-marker')
        for response in responses:
            with self.subTest(response=response):
                self.aws_log.unlink(missing_ok=True)
                result = self.run_script(ACCESS_TOKEN="", SECRET_ID="secret/id", AWS_REGION="us-east-1",
                                         TEST_AWS_RESPONSE=response)
                self.assertNotEqual(result.returncode, 0)
                self.assertTrue(self.aws_log.exists())
                self.assertFalse(self.log.exists())
                self.assertNotIn("sensitive", result.stdout + result.stderr)

    def test_incomplete_registration_is_deleted(self):
        result = self.run_script(MISSING_SECRET="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"])
        self.assertNotIn("management-secret", result.stdout + result.stderr)

    def test_custom_name_is_used_for_registration(self):
        result = self.run_script(RUNNER_NAME='custom "runner"', MISSING_SECRET="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"])

    def test_custom_labels(self):
        for labels in ('["team", "quoted\\\"label"]', '[]'):
            with self.subTest(labels=labels):
                self.log.unlink(missing_ok=True)
                result = self.run_script(RUNNER_LABELS=labels, TEST_EXPECTED_LABELS=labels, MISSING_SECRET="1")
                self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"], result.stderr)

    def test_invalid_labels_fail_before_requests(self):
        for labels in ('', 'bad', '{}', '[1]', '[""]', '[] []'):
            with self.subTest(labels=labels):
                result = self.run_script(RUNNER_LABELS=labels)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("RUNNER_LABELS", result.stderr)
                self.assertFalse(self.log.exists())

    def test_debug_shows_success_and_error_responses(self):
        result = self.run_script(FAIL_DEBUG_POST="1", DEBUG="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('"uuid": "{account}"', result.stderr)
        self.assertIn("invalid runner name", result.stderr)
        self.assertIn('  "error": {\n    "message": "invalid runner name"\n  }', result.stderr)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST"])

    def test_debug_preserves_non_json_error(self):
        result = self.run_script(FAIL_DEBUG_POST="1", NON_JSON="1", DEBUG="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("invalid response", result.stderr)
        self.assertIn("HTTP 400", result.stderr)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST"])

    def test_old_debug_setting_does_not_show_response(self):
        result = self.run_script(FAIL_DEBUG_POST="1", BITBUCKET_DEBUG_RENAME="1")
        self.assertNotIn("invalid runner name", result.stderr)

    def test_debug_only_enabled_by_one(self):
        result = self.run_script(FAIL_POST="1", DEBUG="true")
        self.assertNotIn("secret-value", result.stderr)

    def test_runner_receives_registration_environment(self):
        entrypoint = self.path / "entrypoint.sh"
        entrypoint.write_text("""#!/bin/bash
[[ ${ACCOUNT_UUID:-} == '{account}' ]] || exit 1
[[ ${RUNNER_UUID:-} == '{12345678-1234-1234-1234-123456789abc}' ]] || exit 1
[[ ${OAUTH_CLIENT_ID:-} == 'id' ]] || exit 1
[[ ${OAUTH_CLIENT_SECRET:-} == 'secret-value' ]] || exit 1
""")
        for name in ("ACCOUNT_UUID", "RUNNER_UUID", "OAUTH_CLIENT_ID", "OAUTH_CLIENT_SECRET"):
            self.env.pop(name, None)
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"])

    def test_term_stops_child_and_deletes_registration(self):
        process = subprocess.Popen(["bash", str(self.script)], env=self.env,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            deadline = time.monotonic() + 5
            while not (self.path / "ready").exists() and time.monotonic() < deadline:
                time.sleep(0.05)
            self.assertTrue((self.path / "ready").exists())
            process.send_signal(signal.SIGTERM)
            stdout, stderr = process.communicate(timeout=5)
            self.assertEqual(process.returncode, 143)
            self.assertEqual(self.log.read_text().splitlines(), ["GET", "POST", "DELETE"])
            self.assertNotIn("secret-value", stdout + stderr)
            self.assertNotIn("management-secret", stdout + stderr)
        finally:
            if process.poll() is None:
                process.kill()
                process.communicate()


if __name__ == "__main__":
    unittest.main()