from pathlib import Path
import subprocess,sys,os,tempfile
root=Path(__file__).resolve().parents[1]
os.chdir(root)
exe=os.environ.get('LUAU','luau')
def run(file):
 subprocess.run([exe,'-O2',*sys.argv[1:],str(file)],check=True)
def network(src,test,wide=False):
 source=Path(src+'/init.lua').read_text()
 adapter=Path('tests/adapter.luau').read_text().replace('../src/NetStream/Binary','../'+src+'/Binary')
 with tempfile.NamedTemporaryFile('w',suffix='.luau',dir='tests') as tmp:
  tmp.write(adapter.replace('-- MODULE HERE',source))
  tmp.write('local WIDE = '+str(wide).lower()+'\n'+Path('tests/'+test+'.luau').read_text())
  tmp.flush()
  run(Path(tmp.name).relative_to(root))
run('tests/codec.luau')
network('src/NetStream','edge')
for wide in (False,True):
 network('src/NetStream','network',wide)
print("Version\tp50us\tp95us\tp99us\tmsg/s\tpackets/s\tB/msg\theapDeltaKiB",flush=True)
for src in ('tests/v5','src/NetStream'):
 network(src,'transport')
print("Case\tv5 ns\tv6 ns\tchange",flush=True)
run('tests/bench.luau')
