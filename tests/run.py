"""Run the checked-in sources in the deterministic Roblox adapter."""
from pathlib import Path
import subprocess,sys,os,tempfile
root = Path(__file__).resolve().parents[1]
os.chdir(root)
exe = os.environ.get('LUAU','luau')
def run(file):
    args = [a for a in sys.argv[1:] if a not in ('--million','--only-tests','--only-bench')]
    subprocess.run([exe,'-O2',*args,str(file)],check=True)
def network(src,test,wide=False):
    source = Path(src+'/init.lua').read_text(encoding='utf-8')
    if test == 'counters':
        assert source.count("local serial = 0") == 2
        source = source.replace("local serial = 0","local serial = "+str((2**53 if wide else 2**32)-3),1)
        source = source.replace("local serial = 0","local serial = 4294967293")
        source = source.replace("r.latest[1] % 4294967295 + 1 else 1","r.latest[1] % 4294967295 + 1 else 4294967294")
    adapter = Path('tests/adapter.luau').read_text().replace('../src/NetStream/Binary','../'+src+'/Binary')
    with tempfile.NamedTemporaryFile('w',suffix='.luau',dir='tests',delete=False,encoding='utf-8') as tmp:
        tmp.write(adapter.replace('-- MODULE HERE',source))
        tmp.write('local WIDE = '+str(wide).lower()+'\n'+Path('tests/'+test+'.luau').read_text())
    try:
        run(Path(tmp.name).relative_to(root))
    finally:
        Path(tmp.name).unlink()
if '--only-bench' not in sys.argv:
    run('tests/codec.luau')
    network('src/NetStream','edge')
    network('src/NetStream','regressions')
    network('src/NetStream','recovery')
    for wide in (False,True):
        network('src/NetStream','network',wide)
        network('src/NetStream','compact',wide)
        network('src/NetStream','counters',wide)
    if '--million' in sys.argv:
        run('tests/million-codec.luau')
        network('src/NetStream','million-network',True)
if '--only-tests' not in sys.argv:
    print("Version\tp50us\tp95us\tp99us\tmsg/s\tpackets/s\tB/msg\theapDeltaKiB",flush=True)
    for src in ('tests/v6','src/NetStream'):
        network(src,'transport')
    print("Case\tv6.0 ns\tv6.1 ns\tchange",flush=True)
    run('tests/bench.luau')
