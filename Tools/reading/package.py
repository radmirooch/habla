from pathlib import Path
import base64,wave,json,struct
root=Path('.build/reading')
wav=root/'audio.wav'
with wave.open(str(wav)) as f:ms=round(f.getnframes()*1000/f.getframerate())
html=Path('Tools/reading/demo.html').read_text().replace('@LENGTH@',str(ms)).replace('@CLIPS@',(root/'clips.json').read_text()).replace('@AUDIO@',base64.b64encode(wav.read_bytes()).decode())
samples={}
for key in ['ask','mine','reply','fixed','sample','other','end']:
    file=root/(key+'.wav')
    with wave.open(str(file)) as f:
        raw=f.readframes(f.getnframes())
        nums=struct.unpack('<%dh'%(len(raw)//2),raw)
        peak=max(map(abs,nums))
        bars=[max(map(abs,nums[len(nums)*i//72:len(nums)*(i+1)//72])) for i in range(72)]
    samples[key]=dict(src=base64.b64encode(file.read_bytes()).decode(),bars=[round(100*v/peak) for v in bars])
base=Path('Tools/reading')
html=html.replace('@REVIEWSTYLE@',(base/'review.css').read_text()).replace('@REVIEW@',(base/'review.js').read_text().replace('@SAMPLES@',json.dumps(samples)))
html=html.replace('@SPEAKERSTYLE@',(base/'speakers.css').read_text()).replace('@SPEAKERS@',(base/'speakers.js').read_text())
Path('Habla Demo.html').write_text(html)
