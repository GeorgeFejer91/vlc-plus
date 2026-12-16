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
root=Path(Path('study-path.txt').read_text(encoding='utf-8'))
digest=hashlib.sha256((root/"ledger.json").read_bytes()).hexdigest()
samples=rows("master-samples.v*.jsonl")
events=rows("master-events.v*.jsonl")
inputs=rows("master-inputs.v2.jsonl")
responses=rows("master-responses.v*.jsonl")
print('Answer statuses',[x['status'] for x in responses])
responses=[x for x in responses if x['status']=='submitted']
kinds=[e["eventType"] for e in events]
print("Events",[x for x in kinds if x!="timingGap"],"inputs",len(inputs),"answers",len(responses))
assert kinds.count("videoStart")==3 and kinds.count("videoEnd")==3
plan=json.loads(one("master-plan.v6.json").read_text())
result=json.loads(one("master-result.v6.json").read_text())
recipe=json.loads((root/"ledger.json").read_text())
selected=plan['selected']
assert plan['selector']==dict(languageId='en',languageSelectionPath=['both','en'],presentationTarget='desktop-screen',variantId='variant-3')
assert selected['layout']['profile']==recipe['segments']['P4'] and selected['layout']['issues']==[]
assert selected['feedback']==recipe['segments']['P5'] and selected['policy']==recipe['policy']
for asset in selected['assets']:
    assert hashlib.sha256((root/asset['packageRelativePath']).read_bytes()).hexdigest()==asset['sha256']
assert result['status']=='completed' and result['failureCode'] is None
assert result['completedStepCount']==len(plan['steps'])==11
assert result['recipeSourceByteSha256']==digest==plan['recipeSourceByteSha256']
assert [e['entryId'] for e in events if e['eventType'] in ('formStart','isiStart','videoStart')]==[s['entryId'] for s in plan['steps']]
assert [e['entryId'] for e in events if e['eventType'] in ('formEnd','isiEnd','videoEnd')]==[s['entryId'] for s in plan['steps']]
print('Playback input ids',sorted(set(i["entryId"] for i in inputs)))
assert len(responses)==3 and len(inputs)>=6
assert all(v['responses']['data']=={'details':False} and v['responses']['language']=='en' and v['status']=='submitted' for v in responses)
assert all(e['planIdentitySha256']==plan['planIdentitySha256'] for e in events+samples+inputs+responses)
assert all(x["recipeSourceByteSha256"]==digest and x["sampleRateHz"]==137 for x in samples)
phases=sorted({x['phase'] for x in samples})
elapsed=samples[-1]['observedElapsedMs']-samples[0]['observedElapsedMs']
print("Actual aggregate over elapsed session (including pause)",(len(samples)-1)*1000/elapsed,phases)
assert any(x["valence"]>0 for x in samples)
feedback=recipe['segments']['P5']
expected={key:value for key,value in feedback['fixedMappingValues'].items() if not feedback['mappingEnabled'][key]}
assert expected=={'edgeSmoothness':0.3, 'projectionAmplitude':0.7, 'saturation':1}
assert all(x[key]==value for x in samples for key,value in expected.items())
assert {"playing","questionnaire","interval"}.issubset(phases)
assert {"pause","resume"}.issubset(kinds)
print("Gaps",kinds.count("timingGap"))
for suffix,sep in [('csv',','),('tsv','\t')]:
    with one("master-samples."+suffix).open(encoding="utf-8-sig",newline="") as f:
        data=list(csv.DictReader(f,delimiter=sep))
        assert len(data)==len(samples)
        assert all(int(x['sequence'])==y['sequence'] and x['phase']==y['phase'] and float(x['valence'])==y['valence'] and x['recipeSourceByteSha256']==digest for x,y in zip(data,samples))
recorded,_=pyxdf.load_xdf(str(one('*.xdf')),synchronize_clocks=False,dejitter_timestamps=False)
renderer=selected['feedback']['presentation']['renderer']
print('Renderer',renderer,flush=True)
label={'flubber':'Classic Flubber','grid':'2D Grid','procedural-face':'Responsive Face'}[renderer]
assert set(Path('renderer.txt').read_text().splitlines())=={label}
assert {e['entryId'] for e in events if e['eventType']=='videoStart'}=={i['entryId'] for i in inputs}
receipt={'renderer':renderer,'sha256':digest,'plan':samples[0]['planIdentitySha256'],'events':[k for k in kinds if k!='timingGap'],'timingGaps':kinds.count('timingGap'),'missedSlots':sum(x['missedSlotsBefore'] for x in samples),'observedHzIncludingPause':(len(samples)-1)*1000/elapsed,'steps':[s['entryId'] for s in plan['steps']],'selector':plan['selector'],'frames':Path('frames.txt').read_text().splitlines(),'installedBinary':hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest(),'phases':phases,'samples':len(samples),'inputEdges':len(inputs),'responses':len(responses),'xdf':{},'live':{k:len(v) for k,v in observed.items()}}
if renderer=='flubber':
    assert selected['feedback']['mappingEnabled']['color'] is False
    assert selected['feedback']['mappingEnabled']['saturation'] is False
    assert selected['feedback']['fixedMappingValues']['saturation']==1
    receipt['neutralFill']={'rgb':[0,64,175], 'tolerance':2,'matchingPixels':int(Path('neutral.txt').read_text())}
    assert receipt['neutralFill']['matchingPixels']>=20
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
