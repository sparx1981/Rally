import tempfile,os,sys,time,json,shutil,zipfile,subprocess
from pathlib import Path
from bake_fleet_finish import hidden_window
folder=Path(__file__).resolve().parent/'hopper'
exe=Path(sys.argv[1]).resolve()
for tier in ['ultra','high','medium','low']:
    if '--fleet' in sys.argv: tier='fleet_'+tier
    if '--exterior' in sys.argv: tier='exterior_'+tier
    if '--fleet-exterior' in sys.argv: tier='exterior_fleet_'+tier
    root=folder/tier
    root.mkdir(exist_ok=True)
    size='2048' if tier.endswith(('ultra','high')) else '1024'
    state=Path(tempfile.mkdtemp(dir=root))
    start=time.time()
    proc=subprocess.Popen([str(exe),str(folder/(tier+'.obj')),'--bake-low','--bake-size',size,'--disable-version-checking','--autosave-interval','1'],env=dict(os.environ,SUBCRAFT_DATA=str(state)),creationflags=subprocess.CREATE_NO_WINDOW,startupinfo=hidden_window())
    try:
        while time.time()-start<240:
            time.sleep(2)
            if proc.poll()!=None: raise RuntimeError('SubCraft closed')
            done=False
            for f in state.glob('recovery/*/*.subcraft'):
                if f.stat().st_mtime<start:continue
                try:
                    with zipfile.ZipFile(f) as z:
                        doc=json.loads(z.read('document.json'))
                        sets=doc['texture_sets']
                        maps=[m['kind'] for m in sets[0]['mesh_maps']]
                        if {'normal','position','curvature','ambient_occlusion'} <= set(maps):
                            print(tier,len(sets),maps,flush=True)
                            shutil.copyfile(f,root/'bake.subcraft')
                            done=True
                            break
                except (zipfile.BadZipFile,PermissionError):pass
            if done:break
        else:raise RuntimeError('timeout')
    finally:
        proc.terminate()
        proc.wait()
