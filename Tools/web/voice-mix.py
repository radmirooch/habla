from pathlib import Path
import os, wave, subprocess
p=Path(os.getenv('HABLA_OUT','.build'))/'voices'
p.mkdir(parents=True,exist_ok=True)
for name,indices in [('three',[1,2,0,9,4]),('enroll',[1,4,5])]:
 with wave.open(str(p/(name+'.wav')),'wb') as f:
  f.setparams((1,2,16000,0,'NONE',''))
  for i in indices:
   target=p/f'voice-{i}.wav'
   subprocess.run(['afconvert','-f','WAVE','-d','LEI16@16000','-c','1',f'.build/reading/{i}.wav',target],check=True)
   with wave.open(str(target)) as clip:f.writeframes(clip.readframes(clip.getnframes()))
   f.writeframes(bytes(52800 if name=='three' else 3800))
