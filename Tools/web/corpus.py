"""Generate deterministic Spanish fixtures with installed system voices. No recording."""
import os,json,subprocess,wave
from pathlib import Path
root=Path(os.getenv('HABLA_OUT','.build'))/'speech-corpus'
root.mkdir(parents=True,exist_ok=True)
examples=[
    ('Mónica',175,'Hola, buenos días. Me di cuenta de que tenías razón. ¿Cómo estás?'),
    ('Paulina',178,'No, no quiero café. Quiero agua sin gas, por favor.'),
    ('Mónica',185,'No entiendo. ¿Podés hablar más despacio?'),
    ('Paulina',155,'Yo no sabe dónde está. Nosotros tiene tiempo.'),
    ('Mónica',210,'¿Vos tenés tiempo para tomar un café mañana?'),
    ('Paulina',230,'¿Dónde está la parada del colectivo? No sé cómo llegar al centro.'),
    ('Mónica',195,'No estoy de acuerdo con lo que acabás de decir.'),
    ('Paulina',165,'Necesito ayuda. ¿Me lo podés escribir?'),
    ('Mónica',205,'Si querés podemos ir a la plaza y después podemos tomar algo en el café que está al lado del parque.'),
    ('Paulina',190,'Me gusta el café, pero no me gusta el té.'),
    ('Mónica',170,'Sí, sí, sí. No, no, no. No te entiendo.'),
    ('Paulina',205,'¿Cuánto cuesta? Quiero pagar con tarjeta. ¿Me traés la cuenta?')
]
for i,(voice,rate,text) in enumerate(examples):
    aiff=root/f'{i}.aiff'
    out=root/f'{i}.wav'
    subprocess.run(['say','-v',voice,'-r',str(rate),'-o',str(aiff),text],check=True)
    subprocess.run(['afconvert','-f','WAVE','-d','LEI16@16000','-c','1',aiff,out],check=True)
    with wave.open(str(out)) as wav:
        assert wav.getnframes()>16000 and wav.getframerate()==16000 and wav.getnchannels()==1 and wav.getsampwidth()==2
        (root/f'{i}.pcm').write_bytes(wav.readframes(wav.getnframes()))
(root/'truth.json').write_text(json.dumps(examples,ensure_ascii=False))
print(len(examples),'synthetic samples in',root)
