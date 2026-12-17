import gzip,json,collections,re,sys
words=collections.defaultdict(list)
forms=collections.defaultdict(list)
with gzip.open('.build/ru.gz') as f:
 for line in f:
  if b'"lang_code": "es"' not in line[:220]:continue
  a=json.loads(line)
  if a.get('lang_code')!='es':continue
  w=a['word']
  if not re.fullmatch(r"[a-záéíóúñüÁÉÍÓÚÑÜA-Z -]+",w):continue
  for sense in a.get('senses',[]):
   for g in sense.get('glosses',[]):
    if re.search('[а-яё]',g) and len(g)<170 and g not in words[w]:words[w].append(g)
  for entry in a.get('forms',[]):
   form=entry['form'].lower()
   if re.fullmatch('[a-záéíóúñü]+',form) and w not in forms[form]:forms[form].append(w)
for row in open('Tools/extra.txt'):
 parts=row.strip().split('|')
 if len(parts)==2: words[parts[0]]=parts[1].split(';')
 else:
  for form in parts[1].split():forms[form]=parts[0].split(',')
def meanings(w):
 return [w,' · '.join(words[w][:3])]
result={}
for w in list(words):
 if words[w]:result[w.lower()]=meanings(w)
for form,lemmas in forms.items():
 good=[w for w in lemmas if words[w]]
 if good and form not in result:result[form]=meanings(good[0])
from curate import enrich
enrich(result)
print(len(words),len(result))
json.dump(result,open('Data/words.json','w'),ensure_ascii=False,separators=(',',':'))
