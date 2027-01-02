import json
import os
import tempfile
from pathlib import Path
from contextlib import redirect_stdout
import io
import subprocess
import unittest
from unittest.mock import patch
import router


def result(stdout="", stderr="", code=0):
    return subprocess.CompletedProcess([], code, stdout, stderr)


class RouterTests(unittest.TestCase):
    def test_classification(self):
        for task, tier in [
            ("corrigir ortografia no README", "simple"),
            ("centralizar o botão", "simple"),
            ("implementar inventário", "standard"),
            ("corrigir scripts/world/nav_grid.gd", "complex"),
            ("otimizar IA dos soldados", "complex"),
            ("documentação da arquitetura multiplayer", "critical"),
        ]:
            with self.subTest(task=task):
                self.assertEqual(router.classify(task), tier)

    def test_catalog_paid(self):
        self.assertEqual(router.routes("simple", "gemini-hydrogen-low gemini-helium-medium gemini-pro-orchestrator"),
                         [("gemini-hydrogen-low", None), ("gemini-helium-medium", None), ("gemini-pro-orchestrator", None)])

    def test_catalog_free(self):
        self.assertEqual(router.routes("complex", "gemini-helium-xhigh"), [("gemini-helium-xhigh", None)])

    def test_base_model_effort(self):
        self.assertEqual(router.routes("critical", "gemini-4-neon"), [("gemini-4-neon", "xhigh")])

    def test_unknown_catalog(self):
        with self.assertRaises(RuntimeError):
            router.routes("critical", "claude-sonnet")

    def test_orchestrator_has_no_effort(self):
        cmd = router.command_for("agy", "gemini-pro-orchestrator", None, "prompt", True)
        self.assertNotIn("--effort", cmd)
        self.assertIn("accept-edits", cmd)
        self.assertIn('{"useG1Credits":false}', cmd)

    def test_plan(self):
        self.assertIn("plan", router.command_for("agy", "gemini-helium", "medium", "p", False))

    def test_success(self):
        self.assertEqual(router.agent_result(result(json.dumps({"status":"SUCCESS","response":"test quota"})))[0], "ok")

    def test_quota(self):
        self.assertEqual(router.agent_result(result("", "429 RESOURCE_EXHAUSTED", 1))[0], "quota")
        self.assertEqual(router.agent_result(result('{"status":"ERROR","error":"quota exhausted"}',code=1))[0], "quota")

    def test_soft_denial(self):
        self.assertEqual(router.agent_result(result('{"status":"SUCCESS"}', "tool write denied"))[0], "blocked")

    def test_invalid_json(self):
        self.assertEqual(router.agent_result(result("not JSON"))[0], "blocked")

    @patch("router.invoke")
    def test_game_pass(self, invoke):
        invoke.side_effect = [result("Imported"), result("SUMMARY (30 s simulated)")]
        self.assertTrue(router.game_checks("godot")[0])
        self.assertIn("--import", invoke.call_args_list[0].args[0])

    @patch("router.invoke")
    def test_game_import_error(self, invoke):
        invoke.return_value = result("SCRIPT ERROR: Bad script")
        self.assertFalse(router.game_checks("godot")[0])
        self.assertEqual(invoke.call_count, 1)

    @patch("router.invoke")
    def test_missing_summary(self, invoke):
        invoke.side_effect = [result("Imported"), result("No summary")]
        self.assertFalse(router.game_checks("godot")[0])

    @patch("router.invoke")
    def test_failed_exit_even_with_summary(self, invoke):
        invoke.side_effect = [result("Imported"), result("SUMMARY (30 s simulated)", code=1)]
        self.assertFalse(router.game_checks("godot")[0])

    @patch("router.invoke")
    def test_game_timeout(self, invoke):
        invoke.side_effect = subprocess.TimeoutExpired("godot", 600)
        self.assertFalse(router.game_checks("godot")[0])


class FlowTests(unittest.TestCase):
    def simulate(self, agent_results, checks):
        calls = []
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "project.godot").touch()
            cfg = root / ".gemini" / "antigravity-cli"
            cfg.mkdir(parents=True)
            (cfg / "settings.json").write_text('{"useG1Credits":false}')
            queue = iter(agent_results)
            def fake_invoke(args, timeout=120):
                if args[:2] == ["agy", "models"]:
                    return result("gemini-helium-medium gemini-pro-orchestrator")
                if args[:2] == ["agy", "-p"]:
                    calls.append(args)
                    return next(queue)
                if args[:3] == ["git", "rev-parse", "HEAD"]:
                    return result("abc")
                return result()
            with patch.object(router, "ROOT", root), patch.object(router.Path, "home", return_value=root), \
                 patch.dict(os.environ, {}, clear=True), patch.object(router.shutil, "which", return_value="agy"), \
                 patch.object(router, "invoke", side_effect=fake_invoke), patch.object(router, "git_state", side_effect=["", "", " M scripts/ui/hud.gd", " M scripts/ui/hud.gd"]), \
                 patch.object(router, "check_plan"), patch.object(router, "game_checks", side_effect=checks), \
                 patch.object(router.sys, "argv", ["router.py", "implementar HUD", "--execute", "--apply"]), redirect_stdout(io.StringIO()):
                try:
                    return router.main(), calls
                except RuntimeError as error:
                    return str(error), calls

    def test_escalate_on_regression(self):
        success = result('{"status":"SUCCESS"}')
        status, calls = self.simulate([success, success], [(True, "ok"), (False, "SCRIPT ERROR"), (True, "ok")])
        self.assertEqual(status, 0)
        self.assertEqual(len(calls), 2)
        self.assertIn("gemini-pro-orchestrator", calls[1])
        self.assertIn("SCRIPT ERROR", calls[1][2])

    def test_quota_no_retry(self):
        status, calls = self.simulate([result("", "429 RESOURCE_EXHAUSTED", 1)], [(True, "ok")])
        self.assertIn("Limite atingido", status)
        self.assertEqual(len(calls), 1)

    def test_bad_baseline_no_agent(self):
        status, calls = self.simulate([], [(False, "SCRIPT ERROR")])
        self.assertIn("Baseline falhou", status)
        self.assertEqual(calls, [])


if __name__ == "__main__":
    unittest.main()
