"""Package only the public, self-contained roadmap and component notes."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import runpy
runpy.run_path('Tools/plan/build.py')
files=['README.md','docs/index.html','docs/cover.svg','docs/ROADMAP.md','docs/COMPONENTS.md']
target=Path('Habla Roadmap.zip')
with ZipFile(target.with_suffix('.partial'),'w',ZIP_DEFLATED) as z:
    for filename in files:
        data=Path(filename).read_text()
        assert not any(x in data for x in ('/Users/', 'AGENTS.md', '.local/', 'trycloudflare.com', 'owner-v1.json'))
        z.writestr(filename,data)
target.with_suffix('.partial').replace(target)
with ZipFile(target) as z:
    assert z.namelist()==files and z.testzip() is None
print('PASS only public documentation',target)
