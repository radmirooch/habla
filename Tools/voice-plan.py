"""Generate both clients' enrollment script from the same ordered prompts."""
from pathlib import Path
import json
base=[
"Hola, buenos días. Hoy quiero practicar mi español. Tengo unos minutos libres y me gustaría hablar de mi día.",
"¿Tenés tiempo para tomar un café? ¿Dónde nos encontramos? ¿Te parece bien a las seis o preferís un poco más tarde?",
"¡Qué buena noticia! No lo puedo creer. Hace mucho que quería ir a ese concierto con todos mis amigos.",
"Ayer salí temprano de casa, crucé la plaza y tomé el colectivo. Cuando llegué al trabajo todavía no había nadie.",
"Расскажи по-испански, что ты обычно делаешь утром. Говори в своём темпе все десять секунд."
]
topics=['что видно из окна',
'о любимом блюде',
'как прошёл вчерашний день',
'о планах на выходные',
'как пройти до метро',
'о любимом месте в городе',
'каким был последний отпуск',
'о фильме, который понравился',
'что купишь в магазине',
'чем займёшься вечером',
'как готовишь завтрак',
'какую музыку любишь',
'что сейчас на столе',
'какая сегодня погода',
'о своём увлечении',
'как ты учишь испанский',
'что обычно заказываешь в кафе',
'о поездке мечты',
'о смешном случае',
'как прошла неделя',
'что возьмёшь в дорогу',
'о любимой книге',
'каким будет твой идеальный день',
'что хочешь попробовать впервые']
steps=base+[('Задай несколько вопросов другу на тему «'+t+'».' if i%3==1 else 'Расскажи по-испански '+t+'.')+' Говори естественно десять секунд.' for i,t in enumerate(topics)]
control="Esta tarde voy a caminar por la costa. Si hace buen tiempo, me quedo a ver el atardecer y vuelvo a casa en bicicleta."
assert len(set(steps+[control]))==30
for file,start,end in [('App/Voice.swift',
'    // plan:start',
'    // plan:end'),('Web/voices.js',
'// plan:start',
'// plan:end')]:
 p=Path(file);s=p.read_text()
 text='\n'.join(('    static let ' if file.startswith('App') else 'export const ')+k+' = '+json.dumps(v,ensure_ascii=False,indent=4) for k,v in [('prompts',steps),('control',control),('rounds',[6,30])])
 p.write_text(s[:s.index(start)]+start+'\n'+text+'\n'+s[s.index(end):])
