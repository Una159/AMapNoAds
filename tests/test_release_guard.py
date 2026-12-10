import importlib.util, pathlib, subprocess, sys, tempfile, unittest

ROOT=pathlib.Path(__file__).resolve().parents[1]

class ReleaseGuardTests(unittest.TestCase):
    def test_guard_accepts_repository(self):
        p=subprocess.run([sys.executable, str(ROOT/"scripts/release_guard.py")],
                         cwd=ROOT, text=True, capture_output=True)
        self.assertEqual(p.returncode,0,p.stdout+p.stderr)

    def test_package_is_release_candidate(self):
        control=(ROOT/"control").read_text()
        self.assertRegex(control, r"(?m)^Version: \\d+\\.\\d+\\.\\d+~rc\\d+$")

    def test_custom_rules_fail_safe(self):
        source=(ROOT/"Tweak.xm").read_text()
        self.assertIn('AMGet(@"customRulesEnabled", NO)',source)

if __name__=="__main__":
    unittest.main()
