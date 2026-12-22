import base64
import io
import json
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

from scripts import demo


CONFIG = {
    "subscription_id": "subscription",
    "tenant_id": "tenant",
    "resource_group": "rg-demo",
    "account_id": "/subscriptions/subscription/resourceGroups/rg-demo/providers/Microsoft.CognitiveServices/accounts/aif-demo",
    "account_name": "aif-demo",
    "deployments": {"compliant": "compliant-chat"},
    "endpoint": "https://aif-demo.openai.azure.com",
    "project_endpoint": "https://aif-demo.services.ai.azure.com/api/projects/demo-project",
    "project_name": "demo-project",
    "agents": ["customer-intake"],
    "policy_assignment_id": "/assignments/demo",
    "blocklist_term": "FAP-DEMO-BLOCK-7E3A",
}


def token(claims):
    encoded = base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=")
    return f"header.{encoded}.signature"


class ResponseTests(unittest.TestCase):
    def test_prompt_and_completion_blocks_are_distinct_from_failures(self):
        examples = [
            (400, {"error": {"code": "content_filter"}}, "blocked"),
            (400, {"error": {"inner_error": {"code": "ResponsibleAIPolicyViolation"}}}, "blocked"),
            (200, {"choices": [{"finish_reason": "content_filter"}]}, "blocked"),
            (200, {"choices": [{"finish_reason": "stop"}]}, "allowed"),
            (200, {}, "error"),
            (200, {"choices": [{}]}, "error"),
            (401, {"error": {"code": "Unauthorized"}}, "error"),
            (429, {"error": {"code": "RateLimitReached"}}, "error"),
            (500, {"error": {"code": "content_filter"}}, "error"),
        ]
        for status, body, expected in examples:
            with self.subTest(status=status, body=body):
                result = demo.summarize_response(status, body, {"APIM-Request-ID": "request"})
                self.assertEqual(result["outcome"], expected)
                self.assertEqual(result["request_id"], "request")

    def test_evidence_does_not_store_interaction_text(self):
        body = {
            "choices": [{"finish_reason": "stop", "message": {"content": "private text"}}],
            "error": {"message": "private text"},
            "prompt_filter_results": [{"content_filter_results": {
                "jailbreak": {"filtered": False},
                "personally_identifiable_information": {
                    "filtered": True, "redacted_text": "private text",
                    "sub_categories": [{"text": "private text"}],
                },
            }}],
        }
        rendered = json.dumps(demo.summarize_response(200, body, {}))
        self.assertNotIn("private text", rendered)
        self.assertIn("jailbreak", rendered)

    def test_blocklist_evidence_keeps_filter_metadata_not_matched_text(self):
        body = {"error": {"code": "content_filter", "innererror": {
            "content_filter_result": {"custom_blocklists": [
                {"id": "demo-marker", "filtered": True, "text": "private text"},
                {"id": "invalid", "filtered": "true"},
            ]},
        }}}
        result = demo.summarize_response(400, body, {})
        self.assertEqual(
            result["error_filters"]["custom_blocklists"],
            [{"id": "demo-marker", "filtered": True}],
        )
        self.assertNotIn("private text", json.dumps(result))

    @patch("scripts.demo.urlopen")
    def test_http_filter_error_is_inspectable(self, urlopen):
        urlopen.side_effect = HTTPError(
            CONFIG["endpoint"], 400, "Bad request", {"apim-request-id": "r1"},
            io.BytesIO(b'{"error":{"code":"content_filter"}}'),
        )
        status, body, headers = demo.post_completion(CONFIG["endpoint"], "secret-token", {})
        self.assertEqual(demo.summarize_response(status, body, headers)["outcome"], "blocked")
        request = urlopen.call_args.args[0]
        self.assertEqual(request.full_url, CONFIG["endpoint"] + "/openai/v1/chat/completions")
        self.assertEqual(request.get_header("Authorization"), "Bearer secret-token")


class IdentityTests(unittest.TestCase):
    @patch("scripts.demo.command_json")
    def test_delegated_context_comes_from_the_actual_token(self, command):
        command.side_effect = [
            {"user": {"type": "user"}},
            {"accessToken": token({"scp": "user_impersonation", "oid": "user-id", "tid": "tenant"})},
        ]
        _, context = demo.get_identity(CONFIG, "user")
        self.assertEqual(context["end_user_id"], "user-id")
        self.assertEqual(context["end_user_tenant_id"], "tenant")
        self.assertNotIn("source_ip", context)

    @patch("scripts.demo.command_json")
    def test_application_login_cannot_masquerade_as_user(self, command):
        command.return_value = {"user": {"type": "servicePrincipal"}}
        with self.assertRaisesRegex(demo.DemoError, "requires"):
            demo.get_identity(CONFIG, "user")
        self.assertEqual(command.call_count, 1)

    @patch("scripts.demo.command_json")
    def test_wrong_tenant_or_app_token_is_rejected(self, command):
        for claims in [
            {"oid": "user-id", "tid": "tenant", "idtyp": "app"},
            {"scp": "user_impersonation", "oid": "user-id", "tid": "other-tenant"},
        ]:
            command.side_effect = [
                {"user": {"type": "user"}}, {"accessToken": token(claims)},
            ]
            with self.assertRaises(demo.DemoError):
                demo.get_identity(CONFIG, "user")

    @patch("scripts.demo.command_json")
    def test_application_mode_does_not_invent_user_context(self, command):
        command.side_effect = [
            {"user": {"type": "servicePrincipal"}},
            {"accessToken": token({"idtyp": "app", "tid": "tenant"})},
        ]
        _, context = demo.get_identity(CONFIG, "application")
        self.assertEqual(context, {"application_name": "foundry-and-purview-demo"})


class ResourceValidationTests(unittest.TestCase):
    @patch("scripts.demo.arm_get")
    @patch("scripts.demo.command_json")
    def test_endpoints_come_from_resources_in_the_active_tenant(self, command, arm_get):
        project_id = CONFIG["account_id"] + "/projects/demo-project"
        command.return_value = {"id": "subscription", "tenantId": "tenant"}
        arm_get.side_effect = [
            {
                "id": CONFIG["account_id"],
                "name": "aif-demo",
                "type": "Microsoft.CognitiveServices/accounts",
                "kind": "AIServices",
            },
            {
                "id": project_id,
                "name": "demo-project",
                "type": "Microsoft.CognitiveServices/accounts/projects",
            },
        ]

        endpoints = demo.verify_foundry_resource(CONFIG, include_project=True)

        self.assertEqual(endpoints["endpoint"], "https://aif-demo.openai.azure.com")
        self.assertEqual(
            endpoints["project_endpoint"],
            "https://aif-demo.services.ai.azure.com/api/projects/demo-project",
        )

    @patch("scripts.demo.arm_get")
    @patch("scripts.demo.command_json")
    def test_rejects_resource_not_matching_config_before_fetching_token(self, command, arm_get):
        command.return_value = {"id": "subscription", "tenantId": "tenant"}
        arm_get.return_value = {
            "id": CONFIG["account_id"],
            "name": "attacker-account",
            "type": "Microsoft.CognitiveServices/accounts",
            "kind": "AIServices",
        }

        with self.assertRaisesRegex(demo.DemoError, "does not match"):
            demo.verify_foundry_resource(CONFIG)


class ScenarioTests(unittest.TestCase):
    def test_payload_uses_managed_inference_and_synthetic_correlation(self):
        context = {"end_user_id": "user-id"}
        payload = demo.build_payload(CONFIG, "sensitive-data", "compliant", context, "run-id")
        self.assertEqual(payload["model"], "compliant-chat")
        self.assertEqual(payload["user_security_context"], context)
        self.assertIn("FAPRUN-run-id", payload["messages"][1]["content"])
        self.assertIn("FAP-SENSITIVE-7E3A", payload["messages"][1]["content"])

    @patch("scripts.demo.verify_foundry_resource", side_effect=demo.DemoError("unverified resource"))
    @patch("scripts.demo.get_identity")
    def test_unverified_resource_is_rejected_before_fetching_token(self, identity, verify):
        args = SimpleNamespace(scenario="baseline", deployment="compliant", auth="user", expect=None)
        with self.assertRaisesRegex(demo.DemoError, "unverified"):
            demo.run_scenarios(args, CONFIG)
        identity.assert_not_called()

    @patch("scripts.demo.verify_foundry_resource", return_value={"endpoint": CONFIG["endpoint"]})
    @patch("scripts.demo.post_completion")
    @patch("scripts.demo.get_identity", return_value=("token", {}))
    def test_blocklist_scenario_requires_a_custom_blocklist_signal(self, identity, post, verify):
        args = SimpleNamespace(scenario="blocklist", deployment="compliant", auth="user", expect=None)
        post.return_value = (400, {"error": {"code": "content_filter"}}, {})
        _, passed = demo.run_scenarios(args, CONFIG)
        self.assertFalse(passed)
        post.return_value = (400, {"error": {"code": "content_filter", "innererror": {
            "content_filter_result": {"custom_blocklists": [{"id": "demo-marker", "filtered": True}]},
        }}}, {})
        _, passed = demo.run_scenarios(args, CONFIG)
        self.assertTrue(passed)

    @patch("scripts.demo.verify_foundry_resource", return_value={"endpoint": CONFIG["endpoint"]})
    @patch("scripts.demo.post_completion")
    @patch("scripts.demo.get_identity", return_value=("token", {}))
    def test_observational_scenario_does_not_hide_service_errors(self, identity, post, verify):
        post.return_value = (403, {"error": {"code": "Forbidden"}}, {})
        args = SimpleNamespace(scenario="sensitive-data", deployment="compliant", auth="user", expect=None)
        result, passed = demo.run_scenarios(args, CONFIG)
        self.assertFalse(passed)
        self.assertEqual(result["results"][0]["outcome"], "error")

    @patch("scripts.demo.verify_foundry_resource", return_value={"endpoint": CONFIG["endpoint"]})
    @patch("scripts.demo.post_completion")
    @patch("scripts.demo.get_identity", return_value=("token", {}))
    def test_explicit_dlp_expectation_is_asserted(self, identity, post, verify):
        args = SimpleNamespace(scenario="sensitive-data", deployment="compliant", auth="user", expect="blocked")
        post.return_value = (200, {"choices": [{"finish_reason": "stop"}]}, {})
        _, passed = demo.run_scenarios(args, CONFIG)
        self.assertFalse(passed)
        post.return_value = (400, {"error": {"code": "content_filter"}}, {})
        _, passed = demo.run_scenarios(args, CONFIG)
        self.assertTrue(passed)

    @patch("scripts.demo.command_json")
    def test_arm_pagination_follows_all_pages(self, command):
        command.side_effect = [
            {"value": [{"id": "first"}], "nextLink": "https://management.azure.com/page2"},
            {"value": [{"id": "second"}]},
        ]
        self.assertEqual(demo.arm_list(CONFIG, "/page1"), [{"id": "first"}, {"id": "second"}])

    @patch("scripts.demo.command_json", return_value=[])
    @patch("scripts.demo.arm_list", return_value=[])
    def test_compliance_queries_exact_assignment_and_latest_states(self, arm_list, command):
        result = demo.inspect(CONFIG)
        arguments = command.call_args.args[0]
        self.assertIn(CONFIG["account_id"], arguments)
        self.assertIn(f"policyAssignmentId eq '{CONFIG['policy_assignment_id']}'", arguments)
        self.assertNotIn("--all", arguments)
        self.assertNotIn("--policy-assignment", arguments)
        self.assertIn("NOT compliance", result["policy_note"])

    @patch("scripts.demo.command_json")
    def test_configuration_rejects_non_demo_endpoints(self, command):
        command.return_value = {**CONFIG, "endpoint": "https://example.com"}
        with self.assertRaisesRegex(demo.DemoError, "endpoint"):
            demo.load_config(SimpleNamespace(config=None, terraform_dir=Path("terraform")))

    @patch("scripts.demo.verify_foundry_resource", return_value={
        "endpoint": CONFIG["endpoint"], "project_endpoint": CONFIG["project_endpoint"],
    })
    @patch("scripts.demo.post_json")
    @patch("scripts.demo.get_identity", return_value=("token", {"end_user_id": "user-id"}))
    def test_agent_invocation_preserves_context_and_does_not_save_text(self, identity, post, verify):
        post.return_value = (200, {"status": "completed", "output": [{"text": "private text"}]}, {})
        args = SimpleNamespace(agent="customer-intake", scenario="sensitive-data", auth="user", expect=None)
        result, passed = demo.run_agent(args, CONFIG)
        self.assertTrue(passed)
        url, _, payload = post.call_args.args
        self.assertIn("/agents/customer-intake/endpoint/protocols/openai/responses", url)
        self.assertEqual(payload["user_security_context"]["end_user_id"], "user-id")
        self.assertEqual(payload["user_security_context"]["application_name"], "customer-intake")
        self.assertFalse(payload["store"])
        self.assertNotIn("private text", json.dumps(result))

    @patch("scripts.demo.verify_foundry_resource", return_value={
        "endpoint": CONFIG["endpoint"], "project_endpoint": CONFIG["project_endpoint"],
    })
    @patch("scripts.demo.post_json", return_value=(403, {"error": {"code": "Forbidden"}}, {}))
    @patch("scripts.demo.get_identity", return_value=("token", {}))
    def test_agent_service_errors_are_not_success(self, identity, post, verify):
        args = SimpleNamespace(agent="customer-intake", scenario="sensitive-data", auth="user", expect=None)
        _, passed = demo.run_agent(args, CONFIG)
        self.assertFalse(passed)


class CliTests(unittest.TestCase):
    @patch("scripts.demo.run_scenarios", return_value=({"results": [{"passed": False}]}, False))
    @patch("scripts.demo.load_config", return_value=CONFIG)
    def test_failed_assertion_is_saved_and_returns_nonzero(self, load, run):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "evidence.json"
            arguments = ["demo.py", "--output", str(output), "run"]
            with patch("sys.argv", arguments), patch("sys.stdout", new_callable=io.StringIO):
                self.assertEqual(demo.main(), 1)
            self.assertFalse(json.loads(output.read_text())["results"][0]["passed"])

    @patch("scripts.demo.run_scenarios")
    def test_existing_evidence_is_not_overwritten_or_regenerated(self, run):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "evidence.json"
            output.write_text("original evidence")
            arguments = ["demo.py", "--output", str(output), "run"]
            with patch("sys.argv", arguments), patch("sys.stderr", new_callable=io.StringIO):
                self.assertEqual(demo.main(), 1)
            run.assert_not_called()
            self.assertEqual(output.read_text(), "original evidence")


if __name__ == "__main__":
    unittest.main()
