from pathlib import Path
from struct import pack
def chunk(code,data):
 return code.encode()+pack('>I',len(data)+8)+data
result=b''
for n,code in [(16,'icp4'),(32,'icp5'),(128,'ic07'),(256,'ic08'),(512,'ic09'),(1024,'ic10')]:
 suffix='512x512@2x' if n==1024 else f'{n}x{n}'
 result+=chunk(code,Path(f'.build/Habla.iconset/icon_{suffix}.png').read_bytes())
Path('Data/Habla.icns').write_bytes(chunk('icns',result))
