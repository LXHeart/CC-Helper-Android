import base64, datetime, hashlib, json, pathlib, struct, subprocess, sys, xml.etree.ElementTree as ET, zlib

D = pathlib.Path(__file__).resolve().parent
ROOT = pathlib.Path.cwd()
kind = sys.argv[1]
now = lambda: datetime.datetime.now().astimezone().isoformat()
own = lambda s: s.replace("__miniUx", "__qaUx1811").replace("mini-ux-G.png", "qa-ux-1811-new.png")
base = ["/usr/local/bin/wechatide", "-c", "Codex"]
prj = ["--project", str(ROOT/"miniprogram")]

def call(label, cmd):
    start = now()
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=55)
    try: response = json.loads(proc.stdout)
    except ValueError: response = {"output":proc.stdout}
    if label == "status": response.get("result", {}).pop("loginUser", None)
    data = dict(step=label, start=start, end=now(), command=cmd, exit=proc.returncode, response=response, stderr=proc.stderr)
    with (D/("qa-ux-"+kind+".jsonl")).open("a") as out: print(json.dumps(data,ensure_ascii=False),file=out)
    assert proc.returncode == 0 and response.get("ok"), (label,proc.returncode,response)
    result = response["result"]
    assert not isinstance(result,dict) or (result.get("success") is not False and not result.get("pending")), (label,result)
    if cmd[3] == "automation_evaluate": result = result["result"]["result"]
    print(label,":",str(result)[:250],flush=True)
    return result

def old(label, *, tag=None):
    cmd=json.loads((D/("mini-ux-"+label+".run.json")).read_text())["command"]
    return call(tag or label,[own(x).replace("mini-ux-fixture-args.json","qa-ux-image-args.json").replace("/mini-ux-"+label.removesuffix("-shot")+".png","/qa-ux-"+label.removesuffix("-shot")+".png") for x in cmd])

def element(label,selector,action):
    return call(label,base+["automation_element_action"]+prj+["--selector",selector,"--action",action])

def state():
    return old("compress-result",tag=kind+"-state")

def group(label,busy,selected,values):
    tree=ET.fromstring(element(label,".seg","outerWxml"))
    buttons=tree.findall("./button")
    assert tree.get("aria-role")=="tablist" and [b.get("data-v") for b in buttons]==values
    assert all(b.get("aria-role")=="tab" and b.get("disabled")==str(busy).lower() for b in buttons)
    assert [b.get("data-v") for b in buttons if "on" in b.get("class","").split()]==[selected]
    notes=[n.text for n in list(tree) if "seg-note" in n.get("class","").split()]
    assert notes==(["正在导出，完成后可调整。"] if busy else [])

if kind=="initial":
    src=json.loads((D/"mini-ux-source-baseline.json").read_text())
    assert len(src["files"])==36 and all(hashlib.sha256((ROOT/e["path"]).read_bytes()).hexdigest()==e["sha256"] for e in src["files"])
    status=old("status")
    assert status["versionRelation"]=="equal" and status["loginExpired"] is False
    initial=old("initial-state"); assert initial["pages"]==["pages/overview/index"] and initial["probes"]==[] and not initial["loadError"]
    assert old("restored-state",tag="before-owned-file")["sourceAbsent"]
elif kind=="fixture":
    width,height=277,157
    def chunk(t,data): return struct.pack(">I",len(data))+t+data+struct.pack(">I",zlib.crc32(t+data))
    raw=b"".join(b"\0"+b"".join(bytes(p) for p in ([((22,105,140),(244,173,61),(177,61,96))[(x//40+y//31)%3] for x in range(width)])) for y in range(height))
    png=b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",width,height,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b"")
    (D/"qa-ux-image-args.json").write_text(json.dumps([base64.b64encode(png).decode()]))
    assert old("fixture")["source"].endswith("/qa-ux-1811-new.png")
elif kind=="compress":
    old("compress-nav"); element("choose-before",".btn-primary","outerWxml")
    old("compress-pick"); ready=state(); assert ready["imageReady"] and not ready.get("resultPath")
    old("compress-control"); old("compress-run"); result=state()
    img=ET.fromstring(old("compress-name"))
    assert result["resultPath"] and img.get("src")==result["resultPath"] and img.get("aria-role")=="img" and img.get("aria-label")=="压缩结果预览"
    old("compress-shot")
elif kind in ("grid","stitch"):
    grid=kind=="grid"; key="cols" if grid else "gapPx"; selected="3" if grid else "0"; target="2" if grid else "10"
    values=["2","3","4"] if grid else ["0","10","20","40"]
    old(kind+"-nav"); element("choose-before",".btn-primary","outerWxml"); old(kind+"-pick")
    before=state(); assert before["ready"] and before[key]==int(selected) and not before["exporting"]
    group("normal-group",False,selected,values)
    element("export-before",".btn-primary","outerWxml"); old(kind+"-hold"); old(kind+"-export")
    held=state(); assert held["exporting"] and held["pendingSave"] and held["saveCount"]==before["saveCount"]+1
    group("busy-group",True,selected,values)
    for value in values:
        size=element("size-"+value,'.seg-item[data-v="'+value+'"]',"size")
        assert size["height"]==44 and size["width"]==44
    old(kind+"-disabled-tap"); locked=state(); assert locked[key]==int(selected) and locked["pendingSave"] and locked["exporting"]
    old(kind+"-busy-shot"); old("grid-release" if grid else "stitch-release-failure")
    done=state(); assert not done["pendingSave"] and not done["exporting"]
    assert done["saveCount"]==before["saveCount"]+(9 if grid else 1)
    if grid: assert done["summary"]=="成功 9 张 / 失败 0 张"
    group("restored-group",False,selected,values); old("grid-done-shot" if grid else "stitch-failed-shot")
    element("restored-tap",'.seg-item[data-v="'+target+'"]',"tap"); assert state()[key]==int(target)
    group("new-selection",False,target,values)
elif kind=="restore":
    result=old("restore"); assert all(result["restored"].values()) and result["sourceAbsent"]
    assert len(result["saves"])==10 and [r["fail"] for r in result["saves"]]==[False]*9+[True]
    end=old("restored-state"); assert end["pages"]==["pages/overview/index"] and end["probes"]==[] and end["sourceAbsent"] and not end["loadError"]
else: raise ValueError(kind)
