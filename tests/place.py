"""Generate a self-contained Studio diagnostic place without external assets."""
from pathlib import Path
from xml.etree import ElementTree as ET
import sys
root=Path(__file__).resolve().parents[1]
tests=root/'tests'
out=Path(sys.argv[1]) if len(sys.argv)>1 else root/'NetStream-Studio-v6.3.0-beta.1.rbxlx'
docs=ET.Element('roblox',version='4')
sources=[]
def item(parent,kind,name,code=None):
    node=ET.SubElement(parent,'Item',{'class':kind,'referent':'RBX'+str(len(list(docs.iter("Item"))))})
    props=ET.SubElement(node,'Properties')
    ET.SubElement(props,'string',name='Name').text=name
    if code is not None:
        ET.SubElement(props,'ProtectedString',name='Source').text=code
        sources.append(code)
    return node
def read(name):
    return (tests/name).read_text(encoding="utf-8")
def suite(side):
    # Configure once, run the RTT comparison, then run the bulk test in a fresh scope.
    echo=read('RTT.'+side+'.luau')
    line='local net = require(storage:WaitForChild("NetStream") :: ModuleScript)'
    assert echo.count(line)==1
    echo=echo.replace(line,line+'\nnet.Configure({CompactBundles=true,CompactUIntBatches=true})')
    probe=read('Batch.'+side+'.luau')
    assert probe.count(line)==1
    return echo+'\ndo\n'+probe.split(line,1)[1]+'\nend\n'
item(docs,'Workspace','Workspace')
storage=item(docs,'ReplicatedStorage','ReplicatedStorage')
main=item(storage,'ModuleScript','NetStream',(root/'src/NetStream/init.lua').read_text())
item(main,'ModuleScript','Binary',(root/'src/NetStream/Binary.lua').read_text())
server=item(docs,'ServerScriptService','ServerScriptService')
item(server,'Script','NetStreamEcho',suite('server'))
item(server,'Script','NetStreamTypes',read('RobloxTypes.server.luau'))
first=item(docs,'ReplicatedFirst','ReplicatedFirst')
item(first,'LocalScript','NetStreamClient',suite('client'))
ET.ElementTree(docs).write(out,encoding='utf-8')
assert [e.text for e in ET.parse(out).iter('ProtectedString')]==sources
print('Studio place verified against',len(sources),'script sources')
