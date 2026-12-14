import subprocess,pathlib,json,datetime,hashlib
root=pathlib.Path(__file__).parent
start=datetime.datetime.now(datetime.timezone.utc).isoformat()
cmd=['swift','test','--package-path',str(root/'SharedSettingsKit'),'--scratch-path','/Users/m1/caches/managed/derived/6e6c741447b72c363b25a0e5/SwiftPM','--jobs','1','--filter','LegacyConfirmationTests|SharedAccountSecurityTests|MigrationRecoveryTests']
with open(root/'fixed.log','w') as log:
 p=subprocess.run(cmd,cwd=root,stdout=log,stderr=subprocess.STDOUT)
receipt={'start_utc':start,'end_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'command':cmd,'returncode':p.returncode,'host':'scaleway-mac-2','manifest':'fixed-manifest.json','log_sha256':hashlib.sha256((root/'fixed.log').read_bytes()).hexdigest(),'disk_after':subprocess.check_output(['df','-k','/System/Volumes/Data'],text=True),'memory_after':subprocess.check_output(['memory_pressure','-Q'],text=True),'swap_after':subprocess.check_output(['sysctl','vm.swapusage'],text=True)}
(root/'fixed-result.json').write_text(json.dumps(receipt,indent=2)+'\n')
