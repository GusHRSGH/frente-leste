import io
import json
import os
import tempfile
import unittest
from contextlib import redirect_stdout
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

import router
from test_router import result


class HybridTests(unittest.TestCase):
    def test_simple_prefers_gemini(self):
        self.assertEqual(router.combined_routes("simple", [("hydrogen", "low")], [("haiku", None)])[0][0], "gemini")

    def test_complex_prefers_claude(self):
        self.assertEqual(router.combined_routes("complex", [("orchestrator", None)], [("sonnet", "high")])[0][0], "claude")

    def test_claude_command(self):
        args = router.claude_command_for("claude", "sonnet", "high", "task", True)
        self.assertIn("acceptEdits", args)
        self.assertIn("30", args)
        self.assertNotIn("--dangerously-skip-permissions", args)
        self.assertNotIn("--advisor", args)

    def test_advisor_opt_in(self):
        args = router.claude_command_for("claude", "sonnet", "high", "task", False, True)
        self.assertIn("--advisor", args)
        self.assertIn("opus", args)
        self.assertIn("plan", args)
        self.assertNotIn("--advisor", router.claude_command_for("claude", "opus", "high", "task", False, True))

    def test_advisor_cutoff(self):
        self.assertTrue(router.legacy_advisor_available(datetime(2027, 1, 4, tzinfo=timezone.utc)))
        self.assertFalse(router.legacy_advisor_available(datetime(2027, 1, 5, tzinfo=timezone.utc)))

    def test_claude_success(self):
        status, body = router.claude_result(result('{"type":"result","subtype":"success","is_error":false,"usage":{"input_tokens":1}}'))
        self.assertEqual(status, "ok")
        self.assertEqual(body["usage"]["input_tokens"], 1)

    def test_claude_quota(self):
        self.assertEqual(router.claude_result(result('{"type":"result","subtype":"error","is_error":true,"result":"You have hit your limit"}', code=1))[0], "quota")

    def test_claude_permission_denied(self):
        self.assertEqual(router.claude_result(result('{"type":"result","subtype":"success","is_error":false,"permission_denials":[{}]}'))[0], "blocked")

    def test_claude_max_turns(self):
        self.assertEqual(router.claude_result(result('{"type":"result","subtype":"error_max_turns","is_error":true}'))[0], "blocked")

    def test_confirm_required(self):
        with self.assertRaisesRegex(RuntimeError, "Extra usage"):
            router.prepare_claude(False)

    def test_api_key_blocked(self):
        with patch.dict(os.environ, {"ANTHROPIC_API_KEY":"example"}, clear=True), patch.object(router.shutil, "which", return_value="claude"):
            with self.assertRaisesRegex(RuntimeError, "API/gateway"):
                router.prepare_claude(True)

    def test_subscription_auth(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(router.shutil, "which", return_value="claude"), patch.object(router, "invoke", return_value=result('{"loggedIn":true,"authMethod":"claude.ai"}')):
            self.assertEqual(router.prepare_claude(True), "claude")

    def test_api_auth_rejected(self):
        with patch.dict(os.environ, {}, clear=True), patch.object(router.shutil, "which", return_value="claude"), patch.object(router, "invoke", return_value=result('{"loggedIn":true,"authMethod":"api_key"}')):
            with self.assertRaisesRegex(RuntimeError, "assinatura"):
                router.prepare_claude(True)


class HybridFlow(unittest.TestCase):
    def simulate(self, responses, checks):
        calls = []
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "project.godot").touch()
            queue = iter(responses)
            def fake(args, timeout=120):
                if args[:2] in (["agy", "-p"], ["claude", "-p"]):
                    calls.append(args)
                    return next(queue)
                if args[:3] == ["git", "rev-parse", "HEAD"]:
                    return result("abc")
                return result()
            with patch.object(router, "ROOT", root), patch.object(router, "prepare_gemini", return_value=("agy", "gemini-pro-orchestrator gemini-4-neon-xhigh")), \
                 patch.object(router, "prepare_claude", return_value="claude"), patch.object(router, "invoke", side_effect=fake), \
                 patch.object(router, "git_state", side_effect=["", "", " M scripts/world/nav_grid.gd", " M scripts/world/nav_grid.gd"]), \
                 patch.object(router, "check_plan"), patch.object(router, "game_checks", side_effect=checks), \
                 patch.object(router.sys, "argv", ["router.py", "corrigir pathfinding", "--provider", "auto", "--confirm-claude-no-extra", "--execute", "--apply"]), redirect_stdout(io.StringIO()):
                try:
                    return router.main(), calls
                except RuntimeError as exc:
                    return str(exc), calls

    def test_regression_escalates_across_providers(self):
        status, calls = self.simulate([result('{"type":"result","subtype":"success","is_error":false}'), result('{"status":"SUCCESS"}')], [(True,"ok"),(False,"SCRIPT ERROR"),(True,"ok")])
        self.assertEqual(status, 0)
        self.assertEqual([c[0] for c in calls], ["claude", "agy"])
        self.assertIn("SCRIPT ERROR", calls[1][2])

    def test_quota_never_switches_provider(self):
        status, calls = self.simulate([result("", "429 rate limit", 1)], [(True,"ok")])
        self.assertIn("Limite atingido", status)
        self.assertEqual([c[0] for c in calls], ["claude"])
