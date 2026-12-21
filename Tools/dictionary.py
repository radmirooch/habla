#!/usr/bin/env python3
"""Build offline dictionaries Data/dict/<lang>-ru.json from the Russian Wiktionary dump.

    python3 Tools/dictionary.py es en it pt     (default: es)

Input: .build/ru.gz, the Kaikki.org (Wiktextract) JSONL dump of ru.wiktionary.org.
Output: {"surface form in lower case": ["lemma", "meaning · meaning"]}, up to 3 meanings.

Spanish adds inflections, Russian reverse translations and curated forms.
Other languages use a cleaner gloss
filter, map "form of" senses to their lemma, add regular inflections the dump lacks
and the short curated lists from Tools/curate.py.
"""
import collections,gzip,json,re,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
sys.path.insert(0,str(ROOT/'Tools'))
from spanish import expand
from curate import enrich,FORMS,rows

DUMP=ROOT/'.build'/'ru.gz'
OUT=ROOT/'Data'/'dict'
# Lower-case letters of each alphabet. Apostrophe is part of words in en and it.
LETTERS={
 'es':'a-záéíóúñü',
 'en':"a-zàâçéèêëïîôöüñæœ'",
 'it':"a-zàèéìíîòóùú'",
 'pt':'a-záâãàçéêíóôõúü',
}

def read(langs,reverse):
    """One pass over the dump; returns {lang: [entry, ...]} in dump order."""
    keys={l:b'"lang_code": "%s"'%l.encode() for l in langs}
    found={l:[] for l in langs}
    with gzip.open(DUMP) as f:
        for line in f:
            head=line[:220]
            if b'"lang_code": "ru"' in head and b'"translations":' in line:
                a=json.loads(line)
                if a.get('lang_code')=='ru':
                    # A figurative or vulgar reverse gloss can be unrelated to
                    # the everyday sense (e.g. English clam). Keep direct articles.
                    if any('Матерные выражения/ru' in s.get('categories',[]) for s in a.get('senses',[])):continue
                    for t in a.get('translations',[]):
                        if re.search(r'перен\.|вульг\.|бран\.|груб\.',t.get('other','')):continue
                        if t.get('lang_code') in keys and t.get('word'):
                            reverse[t['lang_code']][t['word']].append((a['word'],a.get('pos')))
            for l,k in keys.items():
                if k in head:
                    a=json.loads(line)
                    if a.get('lang_code')==l:found[l].append(a)
    return found

def write(lang,result):
    OUT.mkdir(parents=True,exist_ok=True)
    path=OUT/(lang+'-ru.json')
    data=json.dumps(result,ensure_ascii=False,separators=(',',':')).encode('utf-8')
    if len(data)>12_000_000:sys.exit(f'{lang}: dictionary exceeds 12 MB ({len(data)} bytes)')
    path.write_bytes(data)
    return path

# --- Spanish: direct entries take priority over inferred forms. ---
def spanish(entries):
    words=collections.defaultdict(list)
    forms=collections.defaultdict(list)
    for a in entries:
        w=a['word']
        if not re.fullmatch(r"[a-záéíóúñüÁÉÍÓÚÑÜA-Z -]+",w):continue
        for sense in a.get('senses',[]):
            for g in sense.get('glosses',[]):
                if re.search('[а-яё]',g) and len(g)<170 and g not in words[w]:words[w].append(g)
        for entry in a.get('forms',[]):
            form=entry['form'].lower()
            if re.fullmatch('[a-záéíóúñü]+',form) and w not in forms[form]:forms[form].append(w)
    for row in open(ROOT/'Tools'/'extra.txt',encoding='utf-8'):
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
    enrich(result,'es')
    return len(words),result

# --- Other languages ---
NAME=re.compile(r'фамили|(мужское|женское|личное) имя|^\(?имя\b|топоним|^\(?название (города|реки|населённого)')
VARIANT=re.compile(r'^(устар\.\s*|амер\.\s*|брит\.\s*)*(вариант|написание|орфографический вариант)\b')
FORM_OF=re.compile(r'^(?:\S+\.\s*)*форма .*?(?:глагола|существительного|прилагательного|местоимения|числительного|артикля|наречия|предлога)\s+([^\s,;.()]+)\.?$')

def clean(g):
    g=re.sub(r'\s+',' ',g.replace('\u0301','')).strip()
    if not re.search('[а-яё]',g) or NAME.search(g) or VARIANT.search(g):return None
    if g.startswith('то же, что') and ';' in g:g=g.split(';',1)[1].strip()
    for dash in(' — ',' - '):
        # "привет! — неформальное восклицание..." keeps the translation, drops the comment.
        head=g.split(dash,1)[0]
        if dash in g and len(g)>40 and re.search('[а-яё]',head):g=head
    if len(g)>60:g=re.sub(r'\s*\([^()]*\)','',g).strip()
    if len(g)>110 and ';' in g:g=g.split(';')[0].strip()
    g=g.strip(' .;:,—-')
    if len(g)>110 or not re.search('[а-яё]',g):return None
    return g

def vowels(w):
    return len(re.findall('[aeiouy]+',w))

# Some English templates emit only a suffix (stop -> ped, ping).
def english_suffix(w,form):
    return form in ('e','es','s','ies','ied','ying','ed','ing',w[-1]+'ed',w[-1]+'ing')


EN_STRESSED=set('admit commit permit submit prefer refer occur regret forget begin control compel equip omit fit upset transfer infer defer'.split())
EN_UNCHANGED=set('bet burst cast cost cut hit hurt let put read set shut split spread upset'.split())

def base_english(w,pos):
    out=[]
    def s(x):
        if re.search('(s|x|z|ch|sh)$',x):return x+'es'
        if re.search('[^aeiou]y$',x):return x[:-1]+'ies'
        return x+'s'
    cvc=vowels(w)==1 and re.search('[^aeiou][aeiou][^aeiouwxy]$',w)
    if pos=='noun':out.append(s(w))
    elif pos=='verb':
        out.append(s(w))
        if w.endswith('e'):out.append(w+'d')
        elif re.search('[^aeiou]y$',w):out.append(w[:-1]+'ied')
        elif cvc:out.append(w+w[-1]+'ed')
        else:out.append(w+'ed')
        if w.endswith('ie'):out.append(w[:-2]+'ying')
        elif w.endswith('e') and not re.search('(ee|ye|oe)$',w):out.append(w[:-1]+'ing')
        elif cvc:out.append(w+w[-1]+'ing')
        else:out.append(w+'ing')
    elif pos=='adj' and (vowels(w)==1 or re.search('[^aeiou]y$',w)):
        base=w[:-1]+'i' if re.search('[^aeiou]y$',w) else w[:-1] if w.endswith('e') else w+w[-1] if cvc else w
        out+=[base+'er',base+'est'] if not w.endswith('e') else [w+'r',w+'st']
    return out

def english(w,pos):
    """Supplement the shipped entries with regular forms, including incomplete tables."""
    if not re.fullmatch('[a-z]{2,}',w):return []
    if pos=='adj':
        if w in ('one','two','three','four','five','six','ten','good','bad','far','little','many','much','less','more','most','best','worst'):return []
        if re.fullmatch('[^aeiouy]*[aeiouy]+[^aeiouy]+e',w):return [w+'r',w+'st']
        if vowels(w)>2:return []
    forms=base_english(w,pos)
    if pos in ('verb','noun'):
        if w=='quiz':forms[0]='quizzes'
        elif w in ('go','do','echo','hero','potato','tomato'):forms[0]=w+'es'
    if pos=='verb':
        if w in EN_STRESSED or w.endswith('ic'):
            stem=w+('k' if w.endswith('ic') else w[-1])
            forms[1:]=[stem+'ed',stem+'ing']
        if w in EN_UNCHANGED:forms[1]=w
        if w in ('be','singe'):forms[2]=w+'ing'
    return forms

def italian(w,pos):
    out=[]
    if pos=='verb':
        v=w[:-2]+'e' if re.search('[aei]rsi$',w) else w
        m=re.fullmatch(r'(.+)(are|ere|ire)',v)
        if not m:return out
        st,c=m.groups()
        hard=st+'h' if st.endswith(('c','g')) else st
        soft=st[:-1] if st.endswith(('ci','gi')) else st
        def j(stem,ends):
            return [stem+e[1:] if stem.endswith('i') and e.startswith('i') else stem+e for e in ends]
        if c=='are':
            out+=j(st,['o','a','ano','ava','avo','avi','avamo','avano','ai','asti','ò','arono','ando','ato','ata','ati','ate','assi','asse','assero'])
            out+=j(hard,['i','iamo','ino'])
            fut=hard if st.endswith(('c','g')) else soft
            out+=[fut+'er'+e for e in ['ò','ai','à','emo','anno','ei','esti','ebbe','ebbero']]
        else:
            th='e' if c=='ere' else 'i'
            out+=j(st,['o','i','e','iamo',th+'te','ono','a','ano'])
            if c=='ire':out+=[st+'isc'+e for e in ['o','i','e','ono','a','ano']]
            out+=[st+th+e for e in ['vo','vi','va','vamo','vano','sti','rono','rò','rai','rà','remo','ranno','rei','resti','rebbe','rebbero','ssi','sse','ssero']]
            out+=[st+e for e in (['ei','é','erono'] if c=='ere' else ['ii','ì'])]
            out+=[st+'endo']+[st+('ut' if c=='ere' else 'it')+e for e in 'oaie']
    elif pos in('noun','adj') and re.fullmatch('[a-z]+[oae]',w):
        st,e=w[:-1],w[-1]
        h='h' if st.endswith(('c','g')) else ''
        if e=='o':
            out.append(st if st.endswith('i') else st+'i')
            if h:out.append(st+'hi')
            if pos=='adj':out+=[st+'a',st+h+'e']
        elif e=='a':out.append(st+h+'e')
        else:out.append(st+'i')
    return out

def portuguese(w,pos):
    out=[]
    if pos=='verb':
        v=w[:-3] if w.endswith('-se') else w
        m=re.fullmatch(r'(.+)(ar|er|ir)',v)
        if not m:return out
        st,c=m.groups()
        t=c[0]
        if c=='ar':
            soft=st[:-1]+{'c':'qu','g':'gu','ç':'c'}.get(st[-1],st[-1])
            out+=[st+e for e in ['o','as','a','amos','am','aste','ou','aram','ava','avas','ávamos','avam','ando','ado','ada','ados','adas','asse','ássemos','assem','armos','arem']]
            out+=[soft+e for e in ['e','es','emos','em','ei']]
        else:
            hard=st[:-1]+{'c':'ç','g':'j'}.get(st[-1],st[-1]) if not st.endswith('gu') else st[:-1]
            out+=[hard+e for e in ['o','a','as','amos','am']]
            out+=[st+e for e in (['es','e','emos','em'] if c=='er' else ['es','e','imos','em'])]
            out+=[st+t+e for e in ['ste','ram','sse','ssem','rmos','rem','ndo']]
            out+=[st+e for e in ['i','ia','ias','íamos','iam','ido','ida','idos','idas',('eu' if c=='er' else 'iu'),('emos' if c=='er' else 'imos'),('êssemos' if c=='er' else 'íssemos')]]
        out+=[v+e for e in ['ei','ás','á','emos','ão','ia','ias','íamos','iam']]
    elif pos in('noun','adj') and re.fullmatch('[a-záâãàçéêíóôõú]+',w):
        if re.search('[aeiouáéíóú]$',w) and not w.endswith(('ão',)):out.append(w+'s')
        if w.endswith('ção'):out.append(w[:-2]+'ões')
        elif w.endswith('ão'):out+=[w[:-2]+'ões',w[:-2]+'ães',w+'s']
        elif w.endswith('m'):out.append(w[:-1]+'ns')
        elif re.search('[rzs]$',w):out.append(w+'es')
        elif w.endswith('al'):out.append(w[:-1]+'is')
        elif w.endswith('el'):out.append(w[:-2]+'éis')
        elif w.endswith('ol'):out.append(w[:-2]+'óis')
        elif w.endswith('ul'):out.append(w[:-1]+'is')
        elif w.endswith('il'):out.append(w[:-1]+'s')
        if pos=='adj' and w.endswith('o'):out+=[w[:-1]+'a',w[:-1]+'as']
    return out

INFLECT={'en':base_english,'it':italian,'pt':portuguese}
PARTICLES=set('up down out off on in over away back around about through along by across after into for with together apart forward ahead upon'.split())

def generic(lang,entries):
    letters=LETTERS[lang]
    word_re=re.compile("[%s][%s -]*[%s]|[%s]"%(letters,letters,letters,letters))
    form_re=re.compile("[%s]+(?:-[%s]+)*"%(letters,letters))
    norm=lambda s:s.replace('\u2019',"'").replace('\u02bc',"'")
    words=collections.defaultdict(list)   # lemma (as written) -> glosses
    first=collections.defaultdict(dict)   # lemma -> {part of speech: first gloss}
    lemmas={}                             # lower key -> lemma as written
    known=collections.defaultdict(list)   # form -> lemmas
    origin={}                             # (form, lemma) -> part of speech of the paradigm
    pos=collections.defaultdict(set)
    listed=collections.defaultdict(set)   # lemma -> parts of speech whose forms the dump lists
    voiced=set()  # Used only to reconstruct the shipped entries before supplementing them.
    curated=set()
    listed_nouns=set()
    verb_slots=collections.defaultdict(set)  # English forms supplied by the dump
    def link(form,lemma,p):
        if lemma not in known[form]:
            known[form].append(lemma)
            origin.setdefault((form,lemma),p)
    for a in entries:
        w=norm(a['word']).strip()
        p=a.get('pos')
        if not word_re.fullmatch(w.lower()) or len(w.split())>6:continue
        for sense in a.get('senses',[]):
            target=[x['word'] for x in sense.get('form_of',[]) if x.get('word')]
            for g in sense.get('glosses',[]):
                m=FORM_OF.match(g.replace('\u0301',''))
                if target or m or 'form-of' in sense.get('tags',[]):
                    for t in target or ([m.group(1)] if m else []):link(w.lower(),norm(t),p)
                    continue
                g=clean(g)
                if g and g not in words[w]:
                    words[w].append(g)
                    first[w].setdefault(p,g)
        if words[w]:pos[w].add(p)
        if a.get('forms'):listed[w].add(p)
        if a.get('sounds'):voiced.add(w)
        for entry in a.get('forms') or []:
            form=norm(entry.get('form','')).lower()
            if lang=='en' and p=='noun' and form_re.fullmatch(form):listed_nouns.add(w)
            if lang=='en' and p=='verb' and not english_suffix(w,form):
                verb_slots[w].update(entry.get('tags',[]))
            if form_re.fullmatch(form) and form!=w.lower():link(form,w,p)
    for w in [w for w in words if words[w]]:
        k=w.lower()
        # Proper nouns never replace a common word with the same spelling.
        if k in lemmas and w!=k:continue
        lemmas[k]=w
    for lemma,forms,_ in (r.split('|') for r in rows(FORMS.get(lang,''))):
        for form in forms.split():
            known[form]=[lemma]+[x for x in known[form] if x!=lemma]
            origin[(form,lemma)]='verb' if 'verb' in pos[lemma] else None
            if lang=='en':curated.add((lemma,origin[(form,lemma)] or 'noun'))
    def meanings(w,limit=120):
        # Up to 3 senses; later senses only while the line stays short.
        out=words[w][:1]
        for g in words[w][1:3]:
            if len(' · '.join(out+[g]))<=limit:out.append(g)
        return ' · '.join(out)
    def brief(form,w,limit=60):
        # A form repeats one meaning of its lemma, from the matching part of speech.
        g=first[w].get(origin.get((form,w))) or words[w][0]
        if len(g)<=limit:return g
        cut=max(g.rfind(', ',0,limit),g.rfind('; ',0,limit))
        return g[:cut] if cut>=15 else g
    result={k:[w,meanings(w)] for k,w in lemmas.items()}
    explicit={f for f,ls in known.items() if ls}
    # Regular inflections the dump lacks; never override a real headword or listed form.
    inflect=INFLECT[lang]
    for w in list(lemmas.values()):
        if w!=w.lower() or ' ' in w or lang=='en' and w not in voiced:continue
        for p in sorted(pos[w]-listed[w],key=str):
            if p in('noun','adj') and re.search('(ing|ed)$',w):continue
            for form in inflect(w,p):
                if form_re.fullmatch(form) and form not in lemmas and form not in explicit:link(form,w,p)
    # English phrasal verbs: inflect the verb ("give up" -> "gave up", "giving up").
    if lang=='en':
        index=collections.defaultdict(list)
        for form,ls in list(known.items()):
            if ' ' not in form:
                for x in ls:index[x].append(form)
        for w in list(lemmas.values()):
            head,_,rest=w.partition(' ')
            if not rest or not set(rest.split())<=PARTICLES or head not in lemmas or 'verb' not in pos[head]:continue
            for form in index[head]:
                if origin.get((form,head))=='verb' and form+' '+rest not in lemmas:link(form+' '+rest,w,'verb' if 'verb' in pos[w] else 'phrase')
    for form,ls in list(known.items()):
        good=[lemmas[x.lower()] for x in ls if x.lower() in lemmas]
        if not good:continue
        lemma=good[0]
        if form in result:
            # A headword that is also a listed form of another word: keep both readings.
            if form in explicit and lemma.lower()!=form and lemma+':' not in result[form][1]:
                own=result[form][1].split(' · ')[:2]
                result[form][1]=' · '.join(own+[lemma+': '+brief(form,lemma)])
            continue
        result[form]=[lemma,brief(form,lemma)]
    enrich(result,lang)
    if lang=='en':
        # Add only missing keys, after headwords, dump forms and curated contractions.
        for w in lemmas.values():
            for p,g in first[w].items():
                if (w,p) in curated or p not in ('noun','adj','verb'):continue
                if p=='noun' and w in listed_nouns:continue
                if p=='adj' and w.endswith(('ing','ed')):continue
                forms=english(w,p)
                if p=='verb':
                    slots=('third-person','past','gerund')
                    forms=[f for slot,f in zip(slots,forms) if slot not in verb_slots[w]]
                for form in forms:
                    if form not in result:
                        result[form]=[w,meanings(w) if len(first[w])==1 else g]
    return len(lemmas),result

def supplement(lang,result,entries,reverse):
    """Generated forms never displace direct entries. Reviewed corrections come last."""
    if lang=='es':
        expand(result,entries,reverse)
    valid=re.compile('['+LETTERS[lang]+']{3,}')
    added=[]
    for word,pairs in reverse.items():
        if not valid.fullmatch(word) or word in result:continue
        senses=[]
        for ru,pos in pairs:
            if not re.fullmatch('[а-яё]+(?:-[а-яё]+)?',ru):continue
            if pos not in ('noun','verb','adj','adv'):continue
            if pos=='verb' and lang=='it' and not word.endswith(('are','ere','ire')):continue
            if pos=='verb' and lang=='pt' and not word.endswith(('ar','er','ir')):continue
            if ru not in senses:senses.append(ru)
            if lang!='es':added.append((word,pos,ru))
        if senses:result[word]=[word,' · '.join(senses[:3])]
    for word,pos,ru in added:
        for form in (english if lang=='en' else INFLECT[lang])(word,pos):
            if form not in result:result[form]=[word,ru]
    # Retain real place and personal names when the source gives a Russian equivalent.
    for word,pairs in reverse.items():
        key=word.lower()
        if key in result or not valid.fullmatch(key) or not word.istitle():continue
        for ru,pos in pairs:
            if pos in ('noun','name') and re.fullmatch('[А-ЯЁ][а-яё-]{2,}',ru):
                result[key]=[word,ru]
                break
    for row in rows((ROOT/'Tools'/'reading.txt').read_text()):
        code,lemma,forms,meaning=row.split('|')
        if code!=lang:continue
        for form in forms.split():
            result[form]=[lemma or form,meaning]


def main(langs):
    unknown=[l for l in langs if l not in LETTERS]
    if unknown:sys.exit('unknown language: '+' '.join(unknown)+' (known: '+' '.join(LETTERS)+')')
    if not DUMP.exists():sys.exit('missing '+str(DUMP)+' (Kaikki ru.wiktionary JSONL, see docs/PACKS.md)')
    reverse={l:collections.defaultdict(list) for l in langs}
    found=read(langs,reverse)
    for lang in langs:
        count,result=spanish(found[lang]) if lang=='es' else generic(lang,found[lang])
        supplement(lang,result,found[lang],reverse[lang])
        path=write(lang,result)
        print(lang,'headwords',count,'entries',len(result),'bytes',path.stat().st_size,path.relative_to(ROOT))

if __name__=='__main__':
    main(sys.argv[1:] or ['es'])
