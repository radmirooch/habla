from pathlib import Path
import subprocess as sp, json, wave, base64
out=Path('.build/reading')
out.mkdir(exist_ok=True,parents=True)
# One line per utterance. Blocks contain a natural gloss and optional word glosses.
dialog=[
 (0,'¿Tenés|У тебя есть;tiempo|время;para|на;un café?|кофе?|один/кофе?'),
 (1,'Sí,|Да,;pero|но;tengo que|мне нужно|имею/что;salir|выйти;pronto.|скоро.'),
 (2,'Hay|Есть;un lugar|местечко|одно/место;acá|здесь;cerca.|рядом.'),
 (2,'Está|Оно находится;al lado|рядом|у/стороны;del parque.|с парком.|от/парка.'),
 (1,'¿El café|То кафе|это/кафе;de|на;la esquina?|углу?|арт./углу?'),
 (1,'Me dijeron|Мне сказали|мне/сказали;que|что;cerró.|оно закрылось.'),
 (0,'No,|Нет,;cerró|закрылось;el otro.|другое.|арт./другое.'),
 (2,'Ese|То;abre|открывается;todos los días.|каждый день.|все/арт./дни.'),
 (1,'¡Qué bueno!|Как здорово!|как/хорошо!;Vamos|Пойдём;a pie.|пешком.|на/ноге.'),
 (0,'Si|Если;querés,|хочешь,;podemos|можем;cruzar|перейти;la plaza.|площадь.|арт./площадь.'),
 (2,'Así|Так;llegamos|дойдём;en|за;cinco|пять;minutos.|минут.'),
 (1,'Dale,|Давай,;me parece|по-моему,|мне/кажется;bien.|отлично.'),
 (1,'Después|Потом;te cuento|расскажу тебе|тебе/расскажу;lo que pasó.|что случилось.|то/что/случилось.'),
 (2,'¿Qué|Что;pasó?|случилось?;¡Ahora|Теперь;tengo curiosidad!|мне интересно!|имею/любопытство!'),
]
clips=[]
audio=bytearray()
for i,(speaker,txt) in enumerate(dialog):
    blocks=[x.split('|') for x in txt.split(';')]
    for b in blocks:assert len(b[0].split())==len(b[2].split('/')) if len(b)>2 else len(b[0].split())==1,b
    text=' '.join(b[0] for b in blocks)
    a=out/f'{i}.aiff'
    w=out/f'{i}.wav'
    sp.run(['say','-v',['Mónica','Paulina','Reed (Spanish (Mexico))'][speaker],'-r','175','-o',a,text],check=True)
    sp.run(['afconvert','-f','WAVE','-d','LEI16@22050','-c','1',a,w],check=True)
    with wave.open(str(w)) as f: pcm=f.readframes(f.getnframes())
    assert len(pcm)>10000
    clips.append(dict(s=speaker,b=blocks,t=round(len(audio)/44.1),d=round(len(pcm)/44.1)))
    audio.extend(pcm)
    audio.extend(bytes(9000 if i+1<len(dialog) and dialog[i+1][0]==speaker else 19000))
audio.extend(bytes(88200))
(out/'clips.json').write_text(json.dumps(clips,ensure_ascii=False))
with wave.open(str(out/'audio.wav'),'wb') as f:
    f.setparams((1,2,22050,0,'NONE',''));f.writeframes(audio)
print('seconds',len(audio)/44100)
