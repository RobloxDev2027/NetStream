"""Build the requested model and check the exact UTF-8 source of both ModuleScripts."""
from pathlib import Path
from xml.etree import ElementTree as ET
root=Path(__file__).resolve().parents[1]
doc=ET.Element('roblox',version='4')
parent=doc
sources=[]
for name,file in [('NetStream','init.lua'),('Binary','Binary.lua')]:
 parent=ET.SubElement(parent,'Item',{'class':'ModuleScript','referent':'RBX'+name+'V6'})
 props=ET.SubElement(parent,'Properties')
 ET.SubElement(props,'string',name='Name').text=name
 code=(root/'src'/'NetStream'/file).read_bytes().decode()
 sources.append(code)
 ET.SubElement(props,'ProtectedString',name='Source').text=code
target=root/'NetStream-v6.3.0-beta.1.rbxmx'
ET.ElementTree(doc).write(target,encoding='utf-8')
assert [e.text for e in ET.parse(target).iter('ProtectedString')]==sources
print('Both embedded sources match')
