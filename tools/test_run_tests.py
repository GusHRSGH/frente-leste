"""Regression tests for Godot logs that used to pass with exit code zero."""
import unittest

from run_tests import battle_result, validate


class RegressionChecks(unittest.TestCase):
    summary = "==== AUTOBATTLE SUMMARY (6 s simulated) ====\n"
    result = summary + "winner: none (time limit)\n"

    def test_completed_battle(self):
        self.assertEqual(battle_result(self.result), (6, "none (time limit)"))

    def test_dummy_mesh_exception_is_scoped(self):
        message = ('ERROR: Parameter "m" is null.\n'
                   '   at: mesh_get_surface_count (servers/rendering/dummy/storage/mesh_storage.h:120)')
        validate(0, message, headless_battle=True)
        with self.assertRaises(ValueError):
            validate(0, message)
        with self.assertRaises(ValueError):
            validate(0, message.replace("dummy", "other"), headless_battle=True)

    def test_process_failure_overrides_output(self):
        for code in (1, 124, -9):
            with self.subTest(code=code), self.assertRaises(ValueError):
                validate(code, self.result)

    def test_errors_after_pass(self):
        for line in ("SCRIPT ERROR: Invalid call", "SHADER ERROR: compilation failed",
                     "ERROR: Failed to load script", "FAIL  restored game", "Parse Error"):
            with self.subTest(line=line), self.assertRaises(ValueError):
                validate(0, "ALL PASS\n" + line, "ALL PASS")

    def test_missing_completion(self):
        with self.assertRaises(ValueError):
            validate(0, "PASS  first assertion\n", "ALL PASS")
        for log in ("", self.summary, "winner: Wehrmacht", self.result * 2,
                    self.summary + "winner: unknown", self.result.replace("(6 ", "(0 ")):
            with self.subTest(log=log), self.assertRaises(ValueError):
                battle_result(log)


if __name__ == "__main__":
    unittest.main()
