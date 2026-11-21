import pathlib,subprocess,json
P=pathlib.Path(__file__).resolve().parent
def run(label,tool,*args):
 r=subprocess.run(['python3',str(P/'qa-b-02-cli.py'),label,tool,*args],capture_output=True,text=True)
 print(label,r.returncode)
 if r.returncode: raise RuntimeError(r.stdout+r.stderr)
 obj=json.loads((P/('qa-b-02-'+label+'.stdout')).read_text())
 if not obj.get('ok'):raise RuntimeError(str(obj))
 return obj
