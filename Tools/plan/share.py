"""Rebuild the public roadmap (docs/) and check it for private details. README.md is written by hand."""
from pathlib import Path
import runpy
runpy.run_path('Tools/plan/build.py')
files=['docs/index.html','docs/cover.svg','docs/ROADMAP.md','docs/COMPONENTS.md']
for filename in files:
    data=Path(filename).read_text()
    assert not any(x in data for x in ('/Users/', 'AGENTS.md', '.local/', 'trycloudflare.com', 'owner-v1.json')),filename
print('PASS public roadmap',' '.join(files))
