from pathlib import Path
import json
import os
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parent
schema = json.loads((root / "check.json").read_text(encoding="utf-8"))

def command():
    tools = {"{python}": sys.executable, "{bash}": "bash"}
    if os.name == "nt" and "{bash}" in schema["command"]:
        git = shutil.which("git")
        if not git:
            raise RuntimeError("Git Bash is required on Windows.")
        tools["{bash}"] = str(Path(git).resolve().parents[1] / "bin/bash.exe")
    return [tools.get(element, element) for element in schema["command"]]

def run(fixture):
    return subprocess.run([*command(), fixture], cwd=root, capture_output=True,
                          text=True, encoding="utf-8", timeout=45)

if __name__ == "__main__":
    sample = run(schema["sample"])
    assert sample.returncode == 0, sample.stderr
    data = json.loads(sample.stdout)
    assert [[row["printer"], row["verifiedIntervalPages"], row["missingMonths"], row["resets"],
             [month["monthlyDelta"] for month in row["months"]]] for row in data["devices"]] == schema["expected"]
    assert data["devices"][0]["months"][2]["state"] == "counter-reset"
    assert data["devices"][1]["months"][2]["state"] == "baseline"
    invalid = run(schema["invalid"])
    assert invalid.returncode == 2 and invalid.stderr, invalid.stdout
    print("Sample and invalid input checks passed.")

def check_edge_cases():
    from tempfile import TemporaryDirectory

    specification = json.loads((root / "check.json").read_text(encoding="utf-8"))
    with TemporaryDirectory() as folder:
        path = Path(folder) / "case.json"
        for case in specification["edge_cases"]:
            path.write_text(json.dumps(case["input"]), encoding="utf-8")
            result = subprocess.run([*specification["command"], str(path)], cwd=root,
                                    capture_output=True, text=True, encoding="utf-8", timeout=45)
            if "error" in case:
                assert result.returncode == 2 and case["error"] in result.stderr, result
            else:
                assert result.returncode == 0, result.stderr
                output = json.loads(result.stdout)
                assert all(output[key] == value for key, value in case["expected"].items()), output
    print("Edge cases passed.")

check_edge_cases()
