"""Local synthetic speech for the interactive review, never a microphone."""
from pathlib import Path
import subprocess, wave
root=Path('.build/reading')
root.mkdir(exist_ok=True,parents=True)
for key,text in dict(ask='¿Vamos a tomar algo?',mine='Yo no sabe dónde está el café.',reply='Está al lado del parque.',fixed='Yo no sé dónde está el café.',sample='Café.',other='¿Sabés dónde está el museo?',end='Está en la esquina. ¿Vamos?').items():
    f=root/key
    subprocess.run(['say','-v','Paulina' if key in ('mine','fixed','sample') else 'Mónica','-r','150','-o',str(f)+'.aiff',text],check=True)
    subprocess.run(['afconvert','-f','WAVE','-d','LEI16@22050','-c','1',str(f)+'.aiff',str(f)+'.wav'],check=True)
    with wave.open(str(f)+'.wav') as stream:
        assert stream.getnframes()>4000
        print(key,round(stream.getnframes()/stream.getframerate(),2))
