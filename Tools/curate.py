"""Conversational overrides shared by both clients. Preserve existing senses."""
from pathlib import Path
import json
def enrich(items):
    seen=set()
    for row in Path('Tools/context.txt').read_text().splitlines():
        if not row or row.startswith('#'):continue
        surface,lemma,gloss=row.split('|')
        assert surface==surface.lower().strip() and surface not in seen and len(surface.split())<=6
        assert gloss and len(gloss.split(' · ')[0])<=38
        seen.add(surface)
        old=items.get(surface,[surface,''])
        senses=list(dict.fromkeys(gloss.split(' · ')+old[1].split(' · ')))
        items[surface]=[lemma or old[0],' · '.join(x for x in senses if x)]
    return len(seen)
if __name__=='__main__':
    path=Path('Data/words.json')
    items=json.loads(path.read_bytes())
    print(enrich(items),'curated entries, total',len(items))
    path.write_text(json.dumps(items,ensure_ascii=False,separators=(',',':')))
