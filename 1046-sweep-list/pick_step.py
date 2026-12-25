# Runs the real "pick" step of the workflow with a stand-in for `gh api`, which prints the PR's files.
import json,os,re,subprocess,tempfile,yaml,sys
job=yaml.safe_load(open('.github/workflows/godot-tests.yml',encoding='utf-8'))['jobs']['select-tiers']['steps'][-1]
def run(event,files=(),tier=''):
    env={**os.environ,**{k:v for k,v in job['env'].items() if k in('CORE','FEATURES','ART','SWEEPS')},'EVENT_NAME':event,'TIER_INPUT':tier,'PR_NUMBER':'1','REPO':'x','F':'\n'.join(files),'GITHUB_OUTPUT':'tmp_out.txt'}
    open('tmp_out.txt','w').close()
    r=subprocess.run([r'C:\Program Files\Git\bin\bash.exe','-e','-c','gh(){ printf "%s\\n" "$F"; }; python3(){ python "$@" | tr -d "\\r"; }\n'+job['run']],env=env,capture_output=True,text=True)
    out=open('tmp_out.txt').read(); os.remove('tmp_out.txt')
    assert r.returncode==0,r.stderr
    return ' '.join(j['name'] for j in json.loads(re.search(r'tiers=(.*)',out).group(1)))
for f in (['scripts/ui/hud.gd'],['scripts/world/world_gen.gd'],['scripts/ui/hud.gd','scripts/world/world_gen.gd'],['scripts/world/poi_view.gd'],['scripts/ui/minimap.gd'],['tests/sweeps/test_vent_sweep.gd'],['assets/models/items/hand_scanner.glb'],['project.godot'],['COLLABORATION.md'],['VERSION','CHANGELOG.md']):
    print('PR',', '.join(f),'->',run('pull_request',f))
print('push to main ->',run('push')); print('manual tier=all ->',run('workflow_dispatch',tier='all')); print('manual tier=sweeps ->',run('workflow_dispatch',tier='sweeps'))
