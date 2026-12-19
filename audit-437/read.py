import sys,subprocess
from pathlib import Path
args=sys.argv[1:]
with Path('read.log').open('a') as log: print(*args,file=log)
if args[0]=='list':
 subprocess.run(['git','ls-tree','-r','--name-only','HEAD','--',*args[1:]])
else:
 for path in args: subprocess.run(['git','show','HEAD:'+path])
