"""Run a QA batch from the workspace root and freeze its exact command and result."""
import datetime, pathlib, shlex, subprocess, sys
folder = pathlib.Path(__file__).resolve().parent
label, *cmd = sys.argv[1:]
now = lambda: datetime.datetime.now().astimezone().isoformat(timespec='seconds')
with (folder / ('cr1-qa-' + label + '.log')).open('x') as out:
    print('start', now(), '\ncommand', shlex.join(cmd), '\nnode', subprocess.check_output(['node','-v'],text=True).strip(), file=out, flush=True)
    verify = ['python3', '/Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py', '--root', '.', '--verify', str(folder / 'cr1-mini-source-baseline.json')]
    subprocess.run(verify, stdout=out, stderr=subprocess.STDOUT, check=True)
    ret = subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT).returncode
    print('end', now(), 'exit', ret, file=out)
sys.exit(ret)
