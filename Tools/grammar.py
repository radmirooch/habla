#!/usr/bin/env python3
"""Spanish mistakes a Russian speaker often makes. One table for both clients.

    python3 Tools/grammar.py           # write the table into Web/model.js and App/Grammar.swift
    python3 Tools/grammar.py --check   # exit 1 if a client has another table

A rule matches neighbouring words with no punctuation between them:
    a|b  one of the words      @name  one word of a class      #  a number
The answer uses $1, $2 for the matched words. "prev" and "next" name the words
around the match that make it correct Spanish after all, prev "*" means that the
match must open the phrase, next "*" that it must close it. Suggestions only: the
person confirms the text first and decides whether the correction fits.
"""
import json,re,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
inf='hacer comer beber tomar ir ver ser estar tener poder decir hablar trabajar estudiar aprender comprar pagar vivir viajar dormir descansar salir entrar volver venir llegar leer escribir escuchar mirar buscar encontrar esperar ayudar llamar preguntar explicar pensar jugar cocinar caminar correr nadar bailar cantar conocer practicar usar cambiar terminar empezar abrir cerrar poner llevar visitar pasar probar pedir dar saber mandar alquilar reservar'
C={
 'inf':inf,'act':inf.replace(' ver',''),
 'masc':'problema tema idioma sistema clima mapa día programa planeta',
 'fem':'gente mano foto noche leche calle ciudad clase playa casa mesa semana comida palabra persona cosa pregunta respuesta verdad ventana puerta cuenta',
 'masc2':'problema tema idioma sistema clima mapa día planeta',
 'do':inf.replace(' poder','').replace(' saber',''),
 'mascs':'problemas temas idiomas sistemas mapas días años libros amigos meses minutos países',
 'fems':'manos fotos noches calles ciudades clases playas casas mesas semanas personas cosas palabras preguntas respuestas veces horas puertas ventanas',
 'much':'gente comida agua leche música suerte hambre sed ropa plata',
 'span':'años meses semanas días horas minutos año mes semana',
 'dia':'lunes martes miércoles jueves viernes sábado domingo',
 'state':'cansado cansada contento contenta ocupado ocupada enojado enojada preocupado preocupada cansados cansadas contentos ocupados',
 'who':'médico médica profesor profesora estudiante ingeniero ingeniera programador programadora ruso rusa argentino argentina español española abogado abogada',
}
GENDER='Род слова'
R=[]
def add(match,answer,topic,note,transfer,right,prev='',next=''):
    R.append([match,answer,topic,note,transfer,right,prev,next])
def gender(note,transfer,right,*pairs,next=''):
    for m,a in pairs:add(m,a,GENDER,note,transfer,right,'',next)
m='Слова problema, tema, idioma, sistema, mapa и día мужского рода, хотя кончаются на -a.'
gender(m,'Tengo ___ problema. (un/una)','un',('la @masc2','el $2'),('una @masc','un $2'),('esta @masc','este $2'),('esa @masc','ese $2'),('las @mascs','los $2'),('muchas @mascs','muchos $2'),('toda el día|mundo|año|mes|tiempo|rato','todo el $3'))
R[-7][6]='él ella usted no se me te lo quien que'
f='Это слово женского рода: la gente, la mano, la foto, la noche, la calle.'
gender(f,'___ manos (los/las)','las',('el @fem','la $2'),('un @fem','una $2'),('este @fem','esta $2'),('ese @fem','esa $2'),('los @fems','las $2'),('muchos @fems','muchas $2'),('mucho @much','mucha $2'),('todo la noche|semana|gente|vida|casa|mañana|tarde','toda la $3'),('todos las semanas|noches|cosas|personas|mañanas|tardes|casas','todas las $3'))
for r in R:
    if r[0].startswith(('todo la','todos las')):r[6]='sobre del'
    if r[0]=='un @fem':r[7]='a'
    if r[0]=='el @fem':r[7]='a que con'
add('mucho @mascs|@fems','muchos $2','Mucho и muchos','С предметами, которые можно посчитать, нужно множественное число: muchos libros, muchas cosas.','Tengo ___ amigos. (mucho)','muchos')
R[-1][0]='mucho @mascs';add('mucho @fems','muchas $2',*R[-1][2:6])
add('un|una otro|otra','$2','Otro без артикля','Перед otro и otra артикль un или una не нужен.','Quiero ___ café. (ещё один)','otro')
add('muy mucho|mucha|muchos|muchas','$2','Muy и mucho','Mucho уже значит «очень много», muy перед ним не ставят.','Me gusta ___. (очень)','mucho',prev='pienso piensa piensas pensás pensar pensarlo pensado')
add('más mejor|peor','$2','Сравнение','Mejor значит «лучше», peor «хуже». Más перед ними не нужно.','Este café es ___. (лучше)','mejor')
add('buenas días','buenos días','Приветствия','Día мужского рода: buenos días. Но buenas tardes и buenas noches.','___ tardes. (добрый день)','buenas')
add('buenos tardes|noches','buenas $2','Приветствия','Tarde и noche женского рода: buenas tardes, buenas noches. Но buenos días.','___ días. (доброе утро)','buenos')
for a,b in (('primero','primer'),('tercero','tercer')):
    add(a+' día|mes|año|piso|libro|lugar','%s $2'%b,'Краткая форма','Перед существительным мужского рода primero и tercero теряют -o.','Es mi ___ día. (primero)','primer')
add('grande ciudad|problema|casa|amigo|amiga|diferencia','gran $2','Краткая форма','Перед существительным grande сокращается до gran. После него остаётся grande.','Es una ___ ciudad. (grande)','gran',prev='más muy tan menos')
v='Ir a + инфинитив: voy a comer, vamos a ver.'
add('voy|vas|vamos|van @inf','$1 a $2','Ближайшее будущее',v,'Mañana voy ___ trabajar.','a')
add('va @inf','va a $2','Ближайшее будущее',v,'Mañana voy ___ trabajar.','a')
add('tengo|tienes|tenés|tiene|tenemos|tienen @do','$1 que $2','Tener que','«Мне нужно что-то сделать» — tener que + инфинитив.','Tengo ___ estudiar.','que')
add('quiero|quieres|querés|quiere|queremos|quieren|puedo|puedes|podés|puede|podemos|pueden|necesito|necesitas|necesita|necesitamos|debo|debes|debe|debemos a @act','$1 $3','Глагол без a','После querer, poder, necesitar и deber инфинитив идёт сразу, без a.','Quiero ___ español. (учить)','aprender',prev='se me te le nos les')
add('empiezo|empieza|empecé|empezó|empezar|comienzo|comencé|aprendo|aprendí|aprender @inf','$1 a $2','Глагол с a','После empezar, comenzar и aprender перед инфинитивом нужно a.','Empiezo ___ entender.','a')
add('trato|trata|tratar|traté|termino|terminé|acabo|acaba|acabé @inf','$1 de $2','Глагол с de','После tratar, terminar и acabar перед инфинитивом нужно de.','Trato ___ hablar más.','de')
add('depende en|del','depende de','Depender de','Depender требует предлога de.','Depende ___ ti.','de',next='última último primer primera gran buena parte cierta cada este esta ese esa todo');R[-1][0]='depende en'
p='С предлогом con говорят conmigo и contigo, с остальными mí и ti.'
add('con yo','conmigo','Местоимения с предлогом',p,'¿Vienes ___? (со мной)','conmigo',next='mismo misma')
add('con mí','conmigo','Местоимения с предлогом',p,'¿Vienes ___? (со мной)','conmigo',next='*')
add('con ti','contigo','Местоимения с предлогом',p,'Voy ___. (с тобой)','contigo')
add('para|por yo','$1 mí','Местоимения с предлогом',p,'Es para ___. (меня)','mí',next='*')
add('para tú','para ti','Местоимения с предлогом',p,'Es para ___. (тебя)','ti',next='*')
g='Gustar значит «нравиться»: me gusta el café, me gustan los libros.'
add('yo me gusta|gustan','a mí me $3','Gustar',g,'A mí ___ gusta el mar.','me')
add('yo no me gusta|gustan','a mí no me $4','Gustar',g,'A mí ___ gusta el mar.','me')
add('yo gusta|gustan|gusto el|la','me gusta $3','Gustar',g,'___ gusta el café. (мне)','me')
add('yo gusta|gustan|gusto los|las','me gustan $3','Gustar',g,'Me ___ los libros. (gustar)','gustan')
add('yo gusta|gustan','me $2','Gustar',g,'___ gusta el café. (мне)','me')
add('a mí gusta|gustan','a mí me $3','Gustar',g,'A mí ___ gusta el mar.','me')
add('me|te|le|nos|les gusta los|las','$1 gustan $3','Gustar',g,'Me ___ los libros. (gustar)','gustan',next='lunes martes miércoles jueves viernes sábados domingos fines noches mañanas tardes veces')
s='Состояние и согласие выражают через estar: estoy cansado, estoy de acuerdo.'
for a,b in (('soy','estoy'),('eres|sos','estás'),('somos','estamos')):
    add(a+' @state',b+' $2','Ser и estar',s,'Hoy ___ cansado. (yo)','estoy')
    add(a+' de acuerdo',b+' de acuerdo','Ser и estar',s,'___ de acuerdo. (yo)','estoy')
add('estoy @who','soy $2','Ser и estar','Профессию и национальность выражают через ser: soy médico, soy ruso.','___ ingeniero. (yo)','soy')
add('es|está calor','hace calor','Погода','О погоде говорят hace calor, hace frío.','Hoy ___ mucho frío.','hace',prev='siento esto eso',next='humano')
add('es|está mucho calor|frío','hace mucho $3','Погода','О погоде говорят hace calor, hace frío.','Hoy ___ mucho frío.','hace')
add('desde # @span','desde hace $2 $3','Desde hace','Как давно длится действие: desde hace dos años. Desde без hace ставят перед датой.','Vivo aquí desde ___ un año.','hace',next='antes después más atrás de hasta')
add('en el @dia','el $3','Дни недели','День недели идёт с артиклем без en: el lunes, los domingos.','Nos vemos ___ lunes.','el',prev='pienso piensas pensás piensa pensamos piensan pensar pensando pensé pensaba confío',next='santo pasado')
add('en @dia','el $2','Дни недели','День недели идёт с артиклем без en: el lunes, los domingos.','Nos vemos ___ lunes.','el',prev='cae caen cayó disputará',next='santo a o y')
add('me llamo es','me llamo','Знакомство','Me llamo уже значит «меня зовут», es не нужно.','___ llamo Ana. (меня)','me',prev='*')
add('mi llamo','me llamo','Знакомство','Правильно me llamo. Mi значит «мой».','___ llamo Ana. (меня)','me')
add('me nombre es','mi nombre es','Знакомство','«Моё имя» — mi nombre.','___ nombre es Ana. (моё)','mi',prev='que no él ella')
add('qué es tu|su nombre|número|teléfono|dirección|apellido','cuál es $3 $4','Qué и cuál','Когда просят назвать имя, номер или адрес, спрашивают cuál es.','¿___ es tu nombre?','cuál',prev='por')
pairs=dict(tienen='tiene',quieren='quiere',hablan='habla',dicen='dice',van='va',hacen='hace',viven='vive',pueden='puede',saben='sabe',trabajan='trabaja',piensan='piensa',creen='cree')
near='de a con para por en entre sobre'
for a,b in pairs.items():add('la gente '+a,'la gente '+b,'La gente','Gente значит «люди», но глагол нужен в единственном числе.','La gente ___ mucho. (hablar)','habla',prev=near)
for bad,good in dict(buenos='buena',buenas='buena',malos='mala',amables='amable',simpáticos='simpática',felices='feliz',contentos='contenta',cansados='cansada',abiertos='abierta').items():
    for m in ('','muy '):
        for a,b in (('son','es'),('están','está')):
            add('la gente '+a+' '+m+bad,'la gente '+b+' '+m+good,'La gente','Gente значит «люди», но глагол и прилагательное стоят в единственном числе женского рода.','La gente ___ amable. (ser)','es',prev=near)
past=dict(voy='fui',hago='hice',tengo='tuve',estoy='estuve',veo='vi',compro='compré',hablo='hablé',digo='dije',puedo='pude',quiero='quise',salgo='salí',llego='llegué',vamos='fuimos')
for a,b in past.items():
    for x in ('','yo ','no ','yo no '):
        add('ayer|anoche '+x+a,'$1 '+x+b,'Прошедшее время','С ayer и anoche о законченном действии говорят в прошедшем времени.','Ayer ___ al cine. (yo, ir)','fui',prev='desde de')
# yo, tú, él, nosotros, ellos, vos
VERBS={'ser':'soy eres es somos son sos','estar':'estoy estás está estamos están','ir':'voy vas va vamos van','tener':'tengo tienes tiene tenemos tienen tenés','hacer':'hago haces hace hacemos hacen hacés','querer':'quiero quieres quiere queremos quieren querés','poder':'puedo puedes puede podemos pueden podés','decir':'digo dices dice decimos dicen decís','venir':'vengo vienes viene venimos vienen venís','hablar':'hablo hablas habla hablamos hablan hablás','vivir':'vivo vives vive vivimos viven vivís','saber':'sé sabes sabe sabemos saben sabés','trabajar':'trabajo trabajas trabaja trabajamos trabajan trabajás','estudiar':'estudio estudias estudia estudiamos estudian estudiás','pensar':'pienso piensas piensa pensamos piensan pensás','necesitar':'necesito necesitas necesita necesitamos necesitan necesitás','entender':'entiendo entiendes entiende entendemos entienden entendés','comprar':'compro compras compra compramos compran comprás'}
SUBJ=(('yo',0,'yo'),('tú',1,'tú'),('él|ella|usted',2,'ella'),('nosotros|nosotras',3,'nosotros'),('ellos|ellas|ustedes',4,'ellos'))
before='para con de a por sin en y e o ni entre como según hasta sobre'
for verb,line in VERBS.items():
    forms=line.split()
    for who,i,name in SUBJ:
        wrong=[w for w in forms+[verb] if w!=forms[i] and not (i==1 and len(forms)>5 and w==forms[5])]
        if verb=='saber':wrong=[w for w in wrong if w not in('sabes','sabés') and not (i==1 and w=='sé')]
        for no,bad in (('',wrong[:-1]),('no ',wrong[:-1]),('',wrong[-1:]),('no ',wrong[-1:])):
            add(who+' '+no+'|'.join(bad),'$1 '+no+forms[i],verb.capitalize()+' · настоящее время','Глагол согласуют с подлежащим: '+name+' '+forms[i]+'.',
                {'ser':'Ellas ___ de Chile.','ir':'Nosotros ___ al centro.'}.get(verb,'Ella ___ . (%s)'%verb).replace(' .','.') if i!=2 else 'Yo ___. (%s)'%verb,
                {'ser':'son','ir':'vamos'}.get(verb,forms[2]) if i!=2 else forms[0],'*' if bad==[verb] else before,'que')
data={'classes':C,'rules':R}
for r in R:
    n=len(r[0].split());assert all(int(x)<=n for x in re.findall(r'\$(\d)',r[1])),r
    assert all(x[1:] in C for part in r[0].split() for x in part.split('|') if x[0]=='@'),r
text=json.dumps(data,ensure_ascii=False,separators=(',',':'))
TARGETS={'Web/model.js':'const grammar='+text,'App/Grammar.swift':'private let grammarTable=#"""\n'+text+'\n"""#'}
stale=[]
for name,body in TARGETS.items():
    path=ROOT/name;old=path.read_text();a='// grammar:start\n';b='\n// grammar:end'
    new=old[:old.index(a)+len(a)]+body+old[old.index(b):]
    if new!=old:
        stale.append(name)
        if '--check' not in sys.argv:path.write_text(new)
if '--check' in sys.argv and stale:sys.exit('Stale grammar table: '+', '.join(stale)+'. Run python3 Tools/grammar.py')
print('PASS' if '--check' in sys.argv else 'Wrote',len(R),'rules',len(text.encode()),'bytes')
