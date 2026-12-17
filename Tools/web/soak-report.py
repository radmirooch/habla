"""Validate the synthetic 6s loop and compare drift between 5-minute windows."""
import json, math, sys
from pathlib import Path

def metrics(values):
    seq = sorted(values)
    return [round(seq[math.ceil(len(seq)*p)-1]) for p in (.5,.95)]

def report(path):
    data = json.loads(path.read_text())
    cycles = int(path.stem.split('-')[1])
    print(path.name, 'cycles', cycles, 'rows', data['stored'], 'peak DOM', data['peak'])
    assert data['peak']<=80
    if data['stored']!=3*cycles:
        print('WARNING: final stored rows differ by', data['stored']-3*cycles, 'from complete cycles. Inspect pre-stop and end of stream separately.')
    print('Ready offset ms',data.get('readyOffset','unknown, offsets include setup time'))
    for field in ['started','committed']:
        times = data[field]
        assert len(times)==cycles, (field,len(times),cycles)
        offsets = [ms-data.get("readyOffset",0)-i*6000 for i,ms in enumerate(times)]
        if min(offsets)<0 or max(offsets)>=6000:
            print('WARNING: observations outside nominal cycle',sum(not 0<=x<6000 for x in offsets),'min/max',round(min(offsets)),round(max(offsets)))
        print(field,'ms from cycle start p50/p95',metrics(offsets),'first 50',metrics(offsets[:50]),'last 50',metrics(offsets[-50:]))
    span=[end-start for start,end in zip(data['started'],data['committed'])]
    print('draft visible ms p50/p95',metrics(span),'first 50',metrics(span[:50]),'last 50',metrics(span[-50:]))
    if 'stats' in data: print(data['stats'])

if __name__ == '__main__':
    for item in sys.argv[1:]: report(Path(item))
