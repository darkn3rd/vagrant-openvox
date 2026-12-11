"""Regression test for the PATH boundary at the real mise run doctor entry point."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
mise = shutil.which("mise")
if not mise:
    raise SystemExit("Install mise to run this test.")

with tempfile.TemporaryDirectory() as temp:
    project = Path(temp) / "checkout"
    project.mkdir()
    shutil.copytree(root / "scripts", project / "scripts")
    config = (root / "mise.toml").read_text(encoding="utf-8")
    (project / "mise.toml").write_text(config + '\n[env]\n_.path = ["./tool-bin"]\n', encoding="utf-8")
    tool_bin = project / "tool-bin"
    tool_bin.mkdir()
    windows = os.name == "nt"
    tool = tool_bin / ("shellcheck.cmd" if windows else "shellcheck")
    tool.write_text("@echo fixture-shellcheck\n" if windows else "#!/bin/sh\necho fixture-shellcheck\n")
    tool.chmod(0o755)

    env = dict(os.environ, MISE_TRUSTED_CONFIG_PATHS=str(project), NO_COLOR="1")
    for name in ("CONFIG", "DATA", "CACHE", "STATE"):
        env[f"MISE_{name}_DIR"] = str(Path(temp) / name.lower())
    env["PATH"] = os.pathsep.join(
        entry for entry in os.get_exec_path() if entry and not shutil.which("shellcheck", path=entry)
    )

    def run(*args):
        return subprocess.run(
            [mise, *args], cwd=project, env=env, text=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )

    # Prove that this mise environment really does inject the fixture tool.
    probe = run("exec", "--", *(["cmd", "/d", "/c"] if windows else []), "shellcheck", "--version")
    assert probe.returncode == 0 and "fixture-shellcheck" in probe.stdout, probe.stdout

    report = run("run", "doctor").stdout
    assert "[FAIL] shellcheck is not on PATH" in report, report

    env["PATH"] = str(tool_bin) + os.pathsep + env["PATH"]
    report = run("run", "doctor").stdout
    assert "[OK] shellcheck is on PATH" in report, report
    print("mise-only and caller-visible ShellCheck checks passed.")
