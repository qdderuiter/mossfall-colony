from pathlib import Path
import tempfile,subprocess,re,shutil,json
root=Path(__file__).resolve().parent
for i in range(11,20):
 p=root/str(i)
 with tempfile.TemporaryDirectory() as d:
  dest=Path(d)
  for folder in ('scripts','tests','tools'): (dest/folder).mkdir()
  shutil.copy('tools/lint_repo.py',dest/'tools')
  subprocess.run(['git','init','-q',d],check=True)
  def read(n):return (p/n).read_text(encoding='utf-8-sig')
  g=read('remaining.txt')
  s=read('goal_summary.gd')
  t=read('test.txt')
  hook=read('hook.txt').strip()
  runner=Path('tests/test_runner.gd').read_text(encoding='utf8')
  for name in ['goal_summary.gd','goal_summary.gd.uid']:
   if (p/name).exists():shutil.copy(p/name,dest/'scripts')
  for filename,content in [('scripts/goals.gd',Path('scripts/core/goals.gd').read_text(encoding='utf8')+'\n\n'+g),('tests/test_runner.gd',runner+'\n\n'+t)]:
   (dest/filename).write_text(content,encoding='utf8')
   (dest/(filename+'.uid')).touch()
  lr=subprocess.run(['python','tools/lint_repo.py'],cwd=d,capture_output=True,text=True)
  def sig(text,name,ret): return bool(re.search(r'static func '+name+r'\(\s*\w+\s*:\s*String\s*,\s*\w+\s*:\s*int\s*\)\s*->\s*'+ret,text))
  bad=[l for l in (g+s+t).splitlines() if re.search(r':=.*(?:\.get\(|\["|find_by_id)',l) and not re.search(r':=\s*(int|str|float|bool)\(',l)]
  probes=[lr.returncode==0,sig(g,'remaining_for','int'),sig(s,'format_remaining','String') and 'class_name GoalSummary' in s and 'extends RefCounted' in s,(p/'goal_summary.gd.uid').is_file(),bool(re.search(r'if run_core:\n(?:\t\t.*\n)*?\t\t'+re.escape(hook),runner)) and 'func _test_goal_summary()' in t,not bad]
  print(i,''.join(str(int(v)) for v in probes),lr.stderr.strip(),bad)
