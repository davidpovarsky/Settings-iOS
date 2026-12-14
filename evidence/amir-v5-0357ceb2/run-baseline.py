import subprocess,pathlib,json,datetime,time,hashlib,os
root=pathlib.Path(__file__).parent
start=datetime.datetime.now(datetime.timezone.utc).isoformat()
cmd=['swift','test','--package-path',str(root/'SharedSettingsKit'),'--scratch-path','/Users/m1/caches/managed/derived/6e6c741447b72c363b25a0e5/SwiftPM','--jobs','1','--filter','LegacyConfirmationTests']
with open(root/'baseline.log','w') as log:
 p=subprocess.run(cmd,cwd=root,stdout=log,stderr=subprocess.STDOUT)
receipt={'start_utc':start,'end_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'command':cmd,'returncode':p.returncode,'host':'scaleway-mac-2','manifest':'baseline-manifest.json','log_sha256':hashlib.sha256((root/'baseline.log').read_bytes()).hexdigest()}
(root/'baseline-result.json').write_text(json.dumps(receipt,indent=2)+'\n')
