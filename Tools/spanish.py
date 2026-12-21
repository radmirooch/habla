"""Supplement the ES→RU dictionary without replacing direct entries with guesses."""
from collections import defaultdict
from pathlib import Path
import re

WORD = re.compile('[a-záéíóúüñ]+')
STRONG = dict(estar='estuv', tener='tuv', andar='anduv', haber='hub', poner='pus',
              poder='pud', saber='sup', venir='vin', querer='quis', hacer='hic',
              decir='dij', traer='traj', conducir='conduj')
FUTURE = dict(querer='querr', tener='tendr', venir='vendr', poner='pondr',
              caber='cabr', haber='habr', poder='podr', valer='valdr',
              decir='dir', hacer='har', salir='saldr', saber='sabr')
ACCENTS = str.maketrans('áéíóú','aeiou')

def plural(word):
    if word.endswith('z'): return word[:-1]+'ces'
    if word[-1] in 'aeiouáéó': return word+'s'
    if word.endswith(('án','ón','ín','és')): return word.translate(ACCENTS)+'es'
    if word[-1] in 'lnrdj': return word+'es'

def conjugate(w, regular):
    stem = w[:-2]
    if w not in ('ver','ser','ir','haber'):
        ends = 'aba abas ábamos abais aban' if w.endswith('ar') else 'ía ías íamos íais ían'
        for end in ends.split(): yield stem+end
    future = FUTURE.get(w,w)
    for end in 'é ás á emos éis án ía ías íamos íais ían'.split(): yield future+end
    if w in STRONG:
        root = STRONG[w]
        past = root+('eron' if root.endswith('j') else 'ieron')
        yield past
        for end in 'e iste o imos isteis'.split():
            yield 'hizo' if w=='hacer' and end=='o' else root+end
    elif regular:
        if w.endswith('ar'):
            first = stem
            if stem.endswith('c'): first = stem[:-1]+'qu'
            if stem.endswith('g'): first += 'u'
            if stem.endswith('z'): first = stem[:-1]+'c'
            yield first+'é'
            ends = 'aste ó amos asteis aron ando ado ada ados adas'
            past = stem+'aron'
        else:
            ends = 'í iste ió imos isteis ieron iendo ido ida idos idas'
            past = stem+'ieron'
        for end in ends.split(): yield stem+end
    else: return
    for end in 'ra ras ran se ses sen'.split(): yield past[:-3]+end

def expand(result, entries, reverse):
    pos = defaultdict(set)
    for a in entries:
        pos[a['word']].add(a['pos'])
    # Russian headwords whose Spanish translations are missing as articles.
    for word,pairs in reverse.items():
        if word in result or not WORD.fullmatch(word) or len(word)<3: continue
        meanings = []
        for ru,part in pairs:
            if not re.fullmatch('[а-яё-]+',ru) or part not in ('noun','adj','verb','adv'): continue
            if part=='verb' and not word.endswith(('ar','er','ir','se')): continue
            if ru not in meanings: meanings.append(ru)
            pos[word].add(part)
        if meanings: result[word]=[word,' · '.join(meanings[:3])]
    for row in Path(__file__).with_name('spanish.txt').read_text().splitlines():
        if not row or row.startswith('#'): continue
        lemma,forms,meaning=row.split('|')
        for word in forms.split():
            senses=meaning.split(' · ')
            if word in result:
                senses.extend(s for s in result[word][1].split(' · ') if not s.startswith('форма '))
            result[word]=[lemma,' · '.join(list(dict.fromkeys(senses))[:3])[:600]]
    for w in 'hermoso blanco solo mismo último primero'.split(): pos[w].add('adj')
    for w in 'escudero duque duquesa ventero aventura castillo'.split(): pos[w].add('noun')
    for w in 'preguntar responder replicar caminar pasear'.split(): pos[w].add('verb')
    # Store compact glosses for generated forms. Never use a generated form
    # as the source of a second inflection or replace a real article.
    def add(form,w):
        if form and form not in result:
            result[form]=[w,result[w][1].split(' · ')[0].split(';')[0][:110]]
    for w,parts in pos.items():
        if w not in result or len(w)<2 or not WORD.fullmatch(w): continue
        if parts.intersection(('noun','adj')):
            add(plural(w),w)
            if 'adj' in parts and w.endswith('o'):
                add(w[:-1]+'a',w)
                add(w[:-1]+'as',w)
    for w,parts in pos.items():
        if w not in result or 'verb' not in parts or not WORD.fullmatch(w): continue
        if w in ('oír','reír','freír'): continue
        if not w.endswith(('ar','er','ir')): continue
        regular = (w.endswith('ar') and w not in ('dar','estar','andar') or
                   w.endswith('er') and w not in ('ser','ver','leer','creer','caer','haber') and
                   not w.endswith(('eer','aer','olver')) or
                   w.endswith(('bir','vir')) and not w.endswith(('cribir','brir')))
        for form in conjugate(w,regular): add(form,w)
        if w in STRONG or w in ('ser','ir','dar','ver','haber','estar','oír','reír'): continue
        stem=w[:-2]
        if w.endswith('ar'):
            for end in 'as a an áis ad'.split():add(stem+end,w)
        elif not w.endswith(('eer','aer','uir')):
            for end in 'es e en'.split():add(stem+end,w)
            if w.endswith('ir'):
                for end in 'í iste imos isteis ido ida idos idas'.split():add(stem+end,w)
                if not re.search(r'[eo][^aeiou]+$',stem):
                    for end in 'ió ieron iendo iera iesen'.split():add(stem+end,w)
        if regular:
            base=stem+('aron' if w.endswith('ar') else 'ieron')
            for end in 're res ren'.split():add(base[:-3]+end,w)
