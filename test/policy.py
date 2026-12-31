from pathlib import Path
import re
import unittest


class Policy(unittest.TestCase):
    def test_sources(self):
        stages = set()
        for line in Path("Dockerfile").read_text().splitlines():
            if line.startswith("FROM "):
                _, image, _, name = line.split()
                if image not in stages:
                    self.assertRegex(image, r"^(ruby|node):[\w.-]+@sha256:[a-f0-9]{64}$")
                stages.add(name)
        self.assertTrue({"rails", "rails-slim", "rex", "turtle", "wfb", "n2r"} <= stages)

    def test_pins(self):
        pins = list(Path("pins").glob("*.sha256"))
        self.assertTrue(pins)
        for path in pins:
            lines = path.read_text().splitlines()
            self.assertTrue(lines)
            for line in lines:
                self.assertRegex(line, r"^[a-f0-9]{64}  [a-z0-9_-]+-[0-9][\w.-]*\.gem$")

    def test_actions(self):
        workflow = Path(".github/workflows/images.yml").read_text()
        self.assertNotIn("pull_request_target", workflow)
        self.assertNotIn("self-hosted", workflow)
        for action in re.findall(r"uses: (\S+)", workflow):
            self.assertRegex(action, r"^(docker|actions)/[a-z-]+@[a-f0-9]{40}$")
        tests, release = workflow.split("  publish:\n    if:")
        self.assertNotIn(": write", tests)
        self.assertIn("github.ref == 'refs/heads/main'", release)
        self.assertIn("needs: test", release)
        self.assertIn("inputs.publish", release)


if __name__ == "__main__":
    unittest.main()
