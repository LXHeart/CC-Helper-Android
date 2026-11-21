"""Serial gate evidence runner; never changes a gate, its inputs, or its exit status."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

E = Path(__file__).resolve().parent
ROOT = Path.cwd()
COMMANDS = {
    "07-targeted-mutation": ["node", "tools/mutation-check.js"],
    "01-npm-test": ["npm", "test"],
    "02-selfcheck": ["node", "tools/selfcheck.js"],
    "03-dod": ["node", "tools/dod_coverage_check.js"],
    "04-minicheck": ["node", "tools/minicheck.js"],
    "05-mutation-precheck": ["node", "tools/mutation-precheck.js"],
    "06-optimize": ["node", "tools/verify-optimize.js"],
}
name = sys.argv[1]
command = COMMANDS[name]
run = sys.argv[2] if len(sys.argv) > 2 else "run1"
prefix = E / ("qa-gates-repair-" + name + "-" + run)
log_path = prefix.with_suffix(".log")
result_path = prefix.with_suffix(".json")
if log_path.exists() or result_path.exists():
    raise SystemExit("Existing evidence must not be overwritten")
manifest_name = sys.argv[3] if len(sys.argv) > 3 else "qa-gates-input-baseline.json"
manifest = json.loads((E / manifest_name).read_text())


def changed():
    return [f["path"] for f in manifest["files"]
            if not (ROOT / f["path"]).is_file()
            or hashlib.sha256((ROOT / f["path"]).read_bytes()).hexdigest() != f["sha256"]]


def now():
    return datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat()


before = changed()
if before:
    raise SystemExit("Input baseline changed before run: " + json.dumps(before))
env = dict(os.environ)
removed = []
for key in list(env):
    if key.startswith("MUTATION_") or key in ["MINICHECK_NO_SUBGATES", "DUMP_UXA05", "MINICHECK_NO_FSCACHE"]:
        removed.append(key)
        del env[key]
if name == "07-targeted-mutation":
    env["MUTATION_ONLY"] = "M191,M209,M212,M263,M280"
    env["MUTATION_PARALLEL"] = "1"
record = {"run_id": name + "-" + run, "command": command, "cwd": str(ROOT),
          "owner": "/root/qa_test15_intake", "started_at": now(),
          "input_manifest": manifest_name, "input_aggregate": manifest["aggregate_sha256"],
          "removed_environment_overrides": removed, "mutation_overrides": {k:v for k,v in env.items() if k.startswith("MUTATION_")}, "status": "RUNNING", "log": log_path.name}
with log_path.open("xb") as log:
    proc = subprocess.Popen(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, env=env)
    record["pid"] = proc.pid
    result_path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(record, ensure_ascii=False), flush=True)
    code = proc.wait()
record.update({"ended_at": now(), "exit_code": code, "status": "PASS" if code == 0 else "FAIL",
               "input_changes_after": changed(), "process_reaped": True,
               "log_sha256": hashlib.sha256(log_path.read_bytes()).hexdigest()})
result_path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n")
print(json.dumps(record, ensure_ascii=False), flush=True)
sys.exit(code)
