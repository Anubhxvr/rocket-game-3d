"""Runner safety contracts; no Godot process or campaign save is touched."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("earned_runner", Path(__file__).parents[1] / "tools/run_earned_expedition.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


class RunnerContracts(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.validation = self.root / "docs/validation"
        self.validation.mkdir(parents=True)
        (self.validation / "tanker-logistics-checkpoint.json").write_text("{}")
        self.enterContext(patch.object(runner, "ROOT", self.root))
        self.enterContext(patch("sys.argv", ["runner", "--resume-logistics"]))

    def test_nonzero_exit_never_starts_mars_even_with_pass_text(self):
        def run(command, **kwargs):
            if command[0] == "ps":
                return subprocess.CompletedProcess(command, 0, stdout="")
            kwargs["stdout"].write("TANKER LOGISTICS PASS []\n")
            return subprocess.CompletedProcess(command, 1)
        with patch.object(runner.subprocess, "run", side_effect=run) as execute:
            self.assertEqual(runner.main(), 1)
            self.assertEqual(execute.call_count, 2)

    def test_clean_logistics_starts_only_resumable_earned_mars_leg(self):
        def run(command, **kwargs):
            if command[0] == "ps":
                return subprocess.CompletedProcess(command, 0, stdout="")
            marker = ("TANKER LOGISTICS PASS []" if "tests/campaign_tanker_logistics.gd" in command
                      else "CONTINUOUS EARTH–MARS PASS / awaiting delivered Mars orbital tankers")
            kwargs["stdout"].write(marker+"\n")
            return subprocess.CompletedProcess(command, 0)
        with patch.object(runner.subprocess, "run", side_effect=run) as execute:
            self.assertEqual(runner.main(), 0)
            command = execute.call_args_list[-1].args[0]
            self.assertIn("tests/campaign_mars_expedition.gd", command)
            self.assertEqual(command[-2:], ["--", "--resume"])
            self.assertNotIn("--surface-branch", command)

    def test_active_tanker_is_not_duplicated(self):
        with patch.object(runner.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout="godot --script tests/campaign_tanker_logistics.gd")) as execute:
            with self.assertRaisesRegex(RuntimeError, "already active"):
                runner.main()
            self.assertEqual(execute.call_count, 1)

    def test_missing_checkpoint_cannot_start_new_world(self):
        (self.validation / "tanker-logistics-checkpoint.json").unlink()
        with patch.object(runner.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, stdout="")) as execute:
            with self.assertRaisesRegex(RuntimeError, "No tanker checkpoint"):
                runner.main()
            self.assertEqual(execute.call_count, 1)


if __name__ == "__main__":
    unittest.main()
