from pathlib import Path
import sys, subprocess, json, csv, hashlib, time
import pylsl, pyxdf
root=Path("qa/study")
def one(name):
    files=list(root.rglob(name))
    assert len(files)==1, (name,len(files),[str(p) for p in root.rglob("*") if p.is_file()])
    return files[0]
def rows(glob):
    return [json.loads(line) for line in one(glob).read_text(encoding="utf-8-sig").splitlines()]
proc=subprocess.Popen(["node","qa/run.mjs",sys.argv[1]])
streams={}
observed={}
while proc.poll() is None:
    if len(streams)<2:
        for i in pylsl.resolve_streams(wait_time=0.25):
            name=i.name()
            if name in ["P01_AffectResearch","P01_AffectResearchMarkers"] and name not in streams:
                print("Independent LSL",name,i.nominal_srate(),flush=True)
                streams[name]=pylsl.StreamInlet(i)
                streams[name].open_stream(timeout=3)
                observed[name]=[]
    for name,i in streams.items():
        data,stamps=i.pull_chunk(timeout=0.02,max_samples=512)
        observed[name]+=stamps
    time.sleep(0.04)
print("Live sample counts", {k:len(v) for k,v in observed.items()})
assert proc.returncode==0
digest=hashlib.sha256((root/"ledger.json").read_bytes()).hexdigest()
samples=rows("master-samples.v*.jsonl")
events=rows("master-events.v*.jsonl")
inputs=rows("master-inputs.v2.jsonl")
responses=rows("master-responses.v*.jsonl")
kinds=[e["eventType"] for e in events]
print("Events",kinds,"inputs",len(inputs),"answers",len(responses))
assert kinds.count("videoStart")==3 and kinds.count("videoEnd")==3
assert len(responses)>=3 and len(inputs)>=6
assert all(x["recipeSourceByteSha256"]==digest and x["sampleRateHz"]==137 for x in samples)
phases=sorted({x['phase'] for x in samples})
elapsed=samples[-1]['observedElapsedMs']-samples[0]['observedElapsedMs']
print("Actual aggregate over elapsed session (including pause)",(len(samples)-1)*1000/elapsed,phases)
assert any(x["valence"]>0 for x in samples)
for suffix,sep in [('csv',','),('tsv','\t')]:
    with one("master-samples."+suffix).open(encoding="utf-8-sig",newline="") as f:
        assert len(list(csv.DictReader(f,delimiter=sep)))==len(samples)
recorded,_=pyxdf.load_xdf(str(one('*.xdf')),synchronize_clocks=False,dejitter_timestamps=False)
receipt={'sha256':digest,'plan':samples[0]['planIdentitySha256'],'events':kinds,'phases':phases,'samples':len(samples),'inputEdges':len(inputs),'responses':len(responses),'xdf':{},'live':{k:len(v) for k,v in observed.items()}}
for stream in recorded:
    name=stream['info']['name'][0]
    stamps=stream['time_stamps']
    rate=float(stream['info']['nominal_srate'][0])
    receipt['xdf'][name]=[rate,len(stamps)]
    assert len(stamps)>0
    if rate: assert rate==137 and len(stamps)==len(samples)
print(json.dumps(receipt),flush=True)
assert len(recorded)==2 and len(observed)==2 and all(observed.values())
Path('verified.json').write_text(json.dumps(receipt,indent=2))
