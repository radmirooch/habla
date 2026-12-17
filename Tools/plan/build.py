from pathlib import Path
import json,math
src=Path('Tools/plan')
items=[]
for line in (src/'blocks.txt').read_text().splitlines():
 a=line.split('|')
 if line.startswith('#'):
  items.append(dict(id=a[0][1:],title=a[1],q=a[2],test=a[3],tasks=[]))
 else:
  assert len(a)==3 and len(a[2])==2 and set(a[2])<=set('+t~dx-'),a
  items[-1]['tasks'].append(a)
choices=(src/'decisions.txt').read_text().splitlines()
assert len(choices)==len(items)
for item,row in zip(items,choices):
 code,item['decision'],item['open']=row.split('|')
 assert code==item['id']
reports=(src/'status.txt').read_text().splitlines()
assert len(reports)==len(items)
for item,row in zip(items,reports):
 code,item['report']=row.split('|')
 assert code==item['id']
states={'+':'Готово','t':'Проверяем','~':'Частично','d':'Макет','-':'В плане','x':'Не относится'}
def overall(pair):
 applicable=set(pair)-{'x'}
 assert applicable
 if len(applicable)==1:return next(iter(applicable))
 if applicable<={'+','t'}:return 't'
 return '~'
def breakdown(tasks):
 return [sum(overall(t[2])==state for t in tasks) for state in '+t~d-']
for item in items:
 item['combined']=[overall(task[2]) for task in item['tasks']]
count=sum(len(i['tasks']) for i in items)
assert count==61 and len(items)==10
history=[
 ['0.14.0','1.4','Кино с контрастным текстом с первого слова. Выбор слова в субтитрах, словарь и повторение. Исправлены ручные подписи голосов и пауза в PWA.'],
 ['0.13.0','1.3','Общий сценарий знакомства на 1 или 5 минут, контрольная фраза, замена профиля и карта проверок.'],
 ['0.12.0','1.2','Голосовой профиль, определение участников по репликам, карта развития. Нужны испытания в живой беседе.'],
 ['0.11.0','1.1','Преподаватель на Mac, перенос учебных заданий, обновлённый мобильный интерфейс и перевод выражений.'],
 [None,'1.0','Первая PWA со словарём, локальным распознаванием и собственным API для занятий.'],
 ['0.10.0',None,'Роли, проверка своих реплик и персональные задания. Подготовка проекта для iOS.'],
 ['0.9.0 – 0.9.6',None,'Повторы распознанного начала, стабильность черновика, переносы и место для перевода.'],
 ['0.8.0 – 0.8.6',None,'Подсказки в кино, «Как сказать?», поиск, история и выборочный экспорт.'],
 ['0.7',None,'Письменные ответы и повторение.'],['0.6',None,'Личный словарь и прогресс.'],
 ['0.5 – 0.5.2',None,'Быстрые субтитры и разбор фраз во время просмотра.'],
 ['0.4',None,'Звук приложений и плавающее окно на Mac.'],
 ['0.3 – 0.3.1',None,'Подстрочник и компактная вёрстка.'],
 ['0.1 – 0.2',None,'Первые диалоги, локальная речь и испанско-русский словарь.']]
out=Path('docs');out.mkdir(exist_ok=True)
html=(src/'plan.html').read_text()
for k,v in [('BLOCKS',items),('HISTORY',history),('STATES',states)]:
 html=html.replace('@'+k+'@',json.dumps(v,ensure_ascii=False))
wave=''.join(f'<rect x="{i*10+1}" y="{95-h}" width="5" height="{h*2}" rx="2.5" fill="url(#w)" opacity="{.42+.55*i/49:.2f}"/>' for i in range(50) for h in [round(4+70*math.sin(i*.245)**4*(.4+.6*abs(math.sin(i*2.6))))])
art='''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 500 220" fill="none"><defs><linearGradient id="w" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#68f2d3"/><stop offset="1" stop-color="#749cff"/></linearGradient></defs>'''+wave+'''<g font-family="Arial,sans-serif" font-weight="bold"><rect x="90" y="22" width="208" height="56" rx="20" fill="#c1fae8"/><path d="M90 45v39l23-14" fill="#c1fae8"/><text x="111" y="57" font-size="21" fill="#113d42">¿Un café?</text><circle cx="266" cy="50" r="14" fill="#0e7668"/><text x="262" y="55" font-size="14" fill="white">1</text><rect x="219" y="120" width="218" height="56" rx="20" fill="#538bfc"/><path d="M437 155v28l-25-13" fill="#538bfc"/><text x="244" y="155" font-size="21" fill="white">¡Dale, vamos!</text><rect x="106" y="147" width="81" height="40" rx="20" fill="#f1e8ff"/><g fill="#776394"><circle cx="131" cy="167" r="4"/><circle cx="146" cy="167" r="4"/><circle cx="161" cy="167" r="4"/></g></g></svg>'''
(out/'index.html').write_text(html.replace('@ART@',art))
(out/'cover.svg').write_text('''<svg viewBox="0 0 1120 290" xmlns="http://www.w3.org/2000/svg"><rect width="1120" height="290" rx="32" fill="#102842"/><g font-family="Arial,sans-serif" fill="white"><text x="52" y="78" font-size="24" fill="#7be3cb">HABLA    /    ES → RU</text><text x="50" y="155" font-size="48" font-weight="bold">Испанский на слух</text><text x="52" y="214" font-size="23">Субтитры, свой словарь и практика речи</text></g><g transform="translate(590,40)">'''+art.replace('<svg ','<svg width="500" height="220" ')+'</g></svg>')
md='''![Habla — испанский на слух](docs/cover.svg)

# Habla

Читай испанские субтитры в разговоре и во время просмотра видео. Коснись незнакомого выражения, сохрани перевод и вернись к нему в коротком занятии.

**Сейчас проверяем чтение и сохранение слов в кино.** Mac 0.14.0 и Web 1.4 — экспериментальные сборки. Веб-версия для iPhone устанавливается как PWA. Проверка на физическом iPhone и испытания с несколькими людьми ещё впереди.

[Карта развития и история версий](docs/ROADMAP.md) · [Интерактивная версия](docs/index.html)

Для интерактивной карты открой локально `docs/index.html` или опубликуй содержимое `docs` как статический сайт. На GitHub все этапы доступны ниже без JavaScript.

## Как читать карту

«Готово» означает, что описанная функция реализована в сборке. Испытания на физическом iPhone ещё впереди. «Проверяем» означает, что для оценки качества нужны дополнительные испытания. «Частично» означает, что часть сценария отсутствует хотя бы на одной целевой платформе. «Макет» показывает задуманный интерфейс. «В плане» не задаёт дату выпуска.

'''
md+='## Готовность по блокам\n\nКаждая задача учитывается один раз. Функции одной платформы учитываются только там, где применимы.\n\n| Блок | Готово | Проверяем | Частично | Макет | В плане |\n|---|---:|---:|---:|---:|---:|\n'
for i in items:
 md+='| '+i['id']+' · '+i['title']+' | '+' | '.join(map(str,breakdown(i['tasks'])))+' |\n'
md+='| **Всего** | '+' | '.join(map(str,breakdown([t for i in items for t in i['tasks']])))+' |\n\n'
for i in items:
 md+=f"""<details{' open' if i['id']=='05' else ''}>
<summary>{i['id']} · {i['title']}</summary>

{i['q']}

**Сейчас** — {i['report']}

**Решение** — {i['decision']}

**Открытый вопрос** — {i['open']}

| Возможность | Mac | iPhone · PWA |
|---|---|---|
"""
 for a,b,c in i['tasks']:md+=f"| {a} | {states[c[0]]} | {states[c[1]]} |\n"
 md+='\n**Следующая проверка** — '+i['test']+'\n\n</details>\n\n'
md+='''## Конфиденциальность и доступность

Для локальных субтитров не требуется учётная запись. Голосовой профиль создаётся отдельно и удаляется по желанию. Знакомство с голосом не служит для аутентификации. Проверяй автора и расшифровку до разбора ошибок. Для внешнего ИИ требуется отдельное подключение.

Проект готовится к открытому выпуску. Этот обзор не является дистрибутивом. Права на распространение весов, внешних зависимостей и данных проверяются отдельно. [Сведения о компонентах](docs/COMPONENTS.md).
'''
Path('README.md').write_text(md)
(out/'ROADMAP.md').write_text('# Habla · История разработки\n\n| Mac | Web | Что изменилось |\n|---|---|---|\n'+''.join('| '+(a or '—')+' | '+(b or '—')+' | '+c+' |\n' for a,b,c in history)+'\n## Направления\n\n'+''.join('### '+i['id']+' · '+i['title']+'\n\n'+i['q']+'\n\n'+i['report']+'\n\n'+i['decision']+'\n\n'+i['open']+'\n\n'+''.join('- **'+a+'**. '+b+' Mac — '+states[c[0]]+', PWA — '+states[c[1]]+'.\n' for a,b,c in i['tasks'])+'\n'+i['test']+'\n\n' for i in items))
