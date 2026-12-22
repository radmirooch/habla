"""Conversational overrides shared by both clients. Preserve existing senses.

Spanish rows live in Tools/context.txt (surface|lemma|gloss) and Tools/extra.txt.
Other languages keep their short curated lists here: CONTEXT[lang] uses the same
surface|lemma|gloss rows, FORMS[lang] uses the extra.txt form rows
(lemma|form form form|) for frequent irregular forms the dump lacks.

python3 Tools/curate.py [lang]   re-applies the overrides to Data/dict/<lang>-ru.json
"""
from pathlib import Path
import json,re,sys
ROOT=Path(__file__).resolve().parent.parent

CONTEXT={
'en':"""
i'm|i am|я · сокращение от I am
you're|you are|ты · вы · сокращение от you are
he's|he is|он · сокращение от he is / he has
she's|she is|она · сокращение от she is / she has
it's|it is|это · сокращение от it is / it has
we're|we are|мы · сокращение от we are
they're|they are|они · сокращение от they are
that's|that is|это · вот · сокращение от that is
there's|there is|есть · имеется · сокращение от there is
what's|what is|что · сокращение от what is / what has
who's|who is|кто · сокращение от who is
here's|here is|вот · сокращение от here is
let's|let us|давай · давайте
i've|i have|у меня есть · я (уже) · сокращение от I have
you've|you have|у тебя есть · ты (уже) · сокращение от you have
we've|we have|у нас есть · мы (уже) · сокращение от we have
they've|they have|у них есть · они (уже) · сокращение от they have
i'll|i will|я буду · я сделаю · сокращение от I will
you'll|you will|ты будешь · сокращение от you will
he'll|he will|он будет · сокращение от he will
she'll|she will|она будет · сокращение от she will
it'll|it will|это будет · сокращение от it will
we'll|we will|мы будем · сокращение от we will
they'll|they will|они будут · сокращение от they will
i'd|i would|я бы · сокращение от I would / I had
you'd|you would|ты бы · сокращение от you would / you had
he'd|he would|он бы · сокращение от he would / he had
she'd|she would|она бы · сокращение от she would / she had
we'd|we would|мы бы · сокращение от we would / we had
they'd|they would|они бы · сокращение от they would / they had
don't|do not|не · сокращение от do not
doesn't|does not|не · сокращение от does not
didn't|did not|не (в прошлом) · сокращение от did not
can't|cannot|не могу · нельзя · сокращение от cannot
couldn't|could not|не мог · не смог бы · сокращение от could not
won't|will not|не буду · не станет · сокращение от will not
wouldn't|would not|не стал бы · сокращение от would not
shouldn't|should not|не следует · сокращение от should not
isn't|is not|не является · нет · сокращение от is not
aren't|are not|не являются · нет · сокращение от are not
wasn't|was not|не был · не была · сокращение от was not
weren't|were not|не были · сокращение от were not
haven't|have not|не (сделал) · у меня нет · сокращение от have not
hasn't|has not|не (сделал) · у него нет · сокращение от has not
hadn't|had not|не (сделал раньше) · сокращение от had not
mustn't|must not|нельзя · не должен · сокращение от must not
ain't|is not|не · разговорное сокращение от am not / is not
gonna|going to|собираться · буду · разговорное going to
wanna|want to|хотеть · хочу · разговорное want to
gotta|got to|надо · должен · разговорное got to
y'all|you all|вы все · американское разговорное
o'clock|o'clock|часов (о времени) · ровно
thanks|thank|спасибо
thank you|thank you|спасибо · благодарю
you're welcome|you're welcome|пожалуйста · не за что
excuse me|excuse me|извините · простите
how are you|how are you|как дела? · как поживаешь?
nice to meet you|nice to meet you|приятно познакомиться
see you|see you|увидимся · до встречи
of course|of course|конечно
i mean|i mean|то есть · я имею в виду
you know|you know|знаешь · понимаешь
kind of|kind of|вроде · как бы · отчасти
well||хорошо · ну
right||правильно · правый · право
like||как · нравиться
really||действительно · правда
okay||хорошо, ладно
sure||конечно · уверенный
even||даже
still||всё ещё
anyway||в любом случае
stuff||вещи · всякое
guy||парень
guys||ребята
kind||вид · добрый
lot||много
bit||немного · кусочек
bunch||куча
fine||хорошо · нормально
nice||приятный · славный
great||отличный · большой
bad||плохой
awesome||классный, потрясающий
cool||классный · прохладный
will||(будущее время) · воля
may||может · май
might||может быть
must||должен
march||март
mean|mean|значить · иметь в виду
means|mean|значит
meant|mean|имел в виду · значил
get|get|получать · становиться
got|get|получил · есть
getting|get|становится · получает
gone|go|ушёл · пропал
went|go|пошёл · поехал
going|go|идёт · собирается
came|come|пришёл
make||делать
made|make|сделал
took|take|взял
knew|know|знал
thought|think|думал · мысль
said|say|сказал
told|tell|сказал · рассказал
saw|see|видел
looking|look|смотрит · выглядит
look||смотреть · выглядеть
need||нуждаться · нужно
felt|feel|чувствовал
left|leave|ушёл · левый · остался
leave||уходить · оставлять
let||позволять · давайте
put||класть · ставить
set||ставить · набор
ran|run|бежал
turn||поворачивать · очередь
fall||падать · осень
date||дата · свидание
match||матч · совпадать
work||работать · работа
back||назад · спина
bank||банк
light||свет · лёгкий
second||второй · секунда
mine|mine|мой · моё
rest||отдыхать · остальное
point||смысл · точка
home||дом · домой
car||машина
day||день
month||месяц
kids|kid|дети
kid||ребёнок
dog||собака
water||вода
time||время · раз
name||имя
number||число · номер
fun||веселье · весело
busy||занятый
easy||лёгкий · простой
hard||трудный · твёрдый
different||другой · разный
some||несколько · какой-то
little||маленький · мало
a little||немного
pretty||довольно · симпатичный
true||правда · верный
wrong||неправильный · не так
fast||быстрый · быстро
early||рано · ранний
late||поздно · поздний
new||новый
where||где · куда
who||кто
what||что · какой
when||когда
enough||достаточно
too||слишком · тоже
quite||довольно
rather||скорее · довольно
sorry||извините · жаль
please||пожалуйста
hello||здравствуйте · привет
hi||привет
wow||ого!
gonna have to|be going to have to|придётся (разг.)
do you wanna|do you want to|хочешь (разг.)
wanna bet|want to bet|спорим (разг.)
kinda|kind of|как бы (разг.) · вроде
sorta|sort of|вроде (разг.) · как бы
dunno|do not know|не знаю (разг.)
lemme|let me|давай я (разг.) · дай мне
gimme|give me|дай мне (разг.)
gotcha|got you|понял тебя (разг.) · попался
not gonna lie|not going to lie|честно говоря (разг.)
have to||надо · приходится
has to|have to|надо · должен
had to|have to|пришлось · надо было
having to|have to|приходится
have got to||надо · обязательно нужно
used to||раньше · бывало
used to be||раньше был · раньше было
get used to||привыкнуть к
got used to|get used to|привык к
ought to||стоит · следует
had better||лучше бы
would rather||предпочёл бы · лучше бы
would like||хотел бы · хотелось бы
would you like|would like|хочешь · хотите
would you mind||ты не против · вы не против
supposed to|be supposed to|должен · полагается
be able to||мочь · быть в состоянии
sort of||вроде · как бы
what kind of||что за · какой
some kind of||какой-то · что-то вроде
you know what||знаешь что
know what i mean||понимаешь, о чём я
i mean it|mean it|я серьёзно
what do you mean||что ты имеешь в виду · в смысле
how do you know||откуда ты знаешь
you never know||кто знает · мало ли
come on||давай · да ладно
come up with||придумать · предложить
go on||продолжать · происходить
go ahead||давай · начинай
go for it||дерзай · попробуй
go wrong||пойти не так
go to bed||ложиться спать
get along with||ладить с
get rid of||избавиться от
get together||собраться · встретиться
get by||справляться · перебиваться
get dressed||одеться
i get it|get it|я понимаю · до меня дошло
woke up|wake up|проснулся · разбудил
shut up||заткнись (грубо)
grew up|grow up|вырос · повзрослел
show up||появиться · прийти
showed up|show up|появился · пришёл
gave up|give up|сдался · бросил
keep up with||не отставать от · успевать за
hang on||погоди · держись
hang out||проводить время вместе · тусоваться
hold on||подожди · держись
put away||убрать на место
take care of||позаботиться о · заняться
take a break||сделать перерыв
take your time||не торопись
turns out|turn out|оказывается
turned out|turn out|оказалось · получилось
try on||примерить
find out||узнать · выяснить
found out|find out|узнал · выяснил
figure out||разобраться · понять
figured out|figure out|разобрался · понял
look forward to||с нетерпением ждать
looks like|look like|похоже на · похоже, что
sounds like|sound like|похоже на · звучит как
call back||перезвонить
call off||отменить
run out of||остаться без · исчерпать
end up||в итоге оказаться
ended up|end up|в итоге оказался
makes sense|make sense|логично · имеет смысл
let me know|let someone know|дай знать · сообщи мне
let go of||отпустить
cut it out||перестань · хватит
stay up||не ложиться спать
fell asleep|fall asleep|заснул
fell in love|fall in love|влюбился
hang in there||держись
was|be|был · была
were|be|были · был
been|be|был · бывал
did|do|сделал · делал
does|do|делает
could|can|мог · мог бы
would|would|бы
should|should|стоит · следует
found|find|нашёл · обнаружил
gave|give|дал · отдал
kept|keep|продолжал · держал
heard|hear|слышал · услышал
became|become|стал
brought|bring|принёс · привёл
bought|buy|купил
chose|choose|выбрал
drank|drink|выпил · пил
ate|eat|ел · съел
fell|fall|упал
forgot|forget|забыл
met|meet|встретил · познакомился
sat|sit|сидел · сел
sent|send|отправил · прислал
slept|sleep|спал
spoke|speak|говорил · поговорил
spent|spend|потратил · провёл
understood|understand|понял · понимал
won|win|выиграл · победил
wrote|write|написал · писал
broke|break|сломал · разбил
began|begin|начал · начался
wanted|want|хотел
tried|try|пытался · попробовал
asked|ask|спросил · попросил
called|call|позвонил · назвал
started|start|начал · начался
happened|happen|случилось · произошло
says|say|говорит
knows|know|знает
thinks|think|думает · считает
wants|want|хочет
needs|need|нужно · нуждается
makes|make|делает · заставляет
seems|seem|кажется
things|thing|вещи · дела
actually|actually|на самом деле · вообще-то
ever|ever|когда-нибудь · когда-либо
weird|weird|странный
excited|excited|в восторге · взволнован
for sure||точно · наверняка
after all||всё-таки · в конце концов
at first||сначала · поначалу
at the same time||одновременно · в то же время
right away||сразу же · прямо сейчас
so that||чтобы · так что
no problem||без проблем · не за что
no worries||не переживай · ничего страшного
no matter what||что бы ни случилось · несмотря ни на что
no big deal||ничего страшного · пустяк
not at all||совсем нет · не за что
not really||не особо · не совсем
how about||как насчёт · а как же
what about||а как же · как насчёт
how come||почему · как так вышло
how many||сколько
how long||как долго · сколько времени
what if||а что, если · а вдруг
what time is it||который час
oh my god||боже мой
oh well||ну ладно · ну что ж
my bad||моя вина (разг.)
fair enough||ладно · справедливо
all right||ладно · в порядке
all of a sudden||вдруг · внезапно
a lot of||много
lots of||много
a little bit||немного · чуть-чуть
a few||несколько
a couple of||пара · несколько
once in a while||время от времени · изредка
as soon as||как только
as if||как будто · словно
just in case||на всякий случай
instead of||вместо
in front of||перед · на глазах у
on time||вовремя · в срок
first of all||прежде всего · во-первых
most of the time||обычно · чаще всего
from now on||с этого момента · теперь
the other day||на днях · недавно
these days||в последнее время · сейчас
up to you||тебе решать · зависит от тебя
here you go||вот, держи · вот, пожалуйста
i see|see|я вижу · понятно
i guess|guess|наверное · думаю
i bet|bet|наверняка · держу пари
i wonder|wonder|интересно · мне интересно
i feel like|feel like|мне кажется · мне хочется
to be honest||честно говоря
or something||или что-то в этом роде · что ли
and so on||и так далее
more or less||более-менее · примерно
pretty much||практически · в общем-то
the thing is||дело в том, что
the point is||суть в том, что
you guys||вы · ребята
are you kidding||ты шутишь · вы шутите
there is|there be|есть · имеется
there are|there be|есть · имеются
there was|there be|было · был
there were|there be|были
there will be|there be|будет · будут
i'm used to|be used to|я привык к
""",
'it':"""
grazie mille||большое спасибо
prego||пожалуйста · прошу
per favore||пожалуйста
per piacere||пожалуйста
scusa||извини · прости
scusi||извините · простите
buonasera||добрый вечер
buonanotte||спокойной ночи
arrivederci||до свидания
a presto||до скорого
come stai||как дела? · как ты?
come sta||как дела? · как Вы?
va bene||хорошо · ладно
d'accordo||согласен · договорились
non lo so||я не знаю
c'è|esserci|есть · имеется
ci sono|esserci|есть · имеются
dov'è|dove essere|где находится? · где?
com'è|come essere|какой? · как?
cos'è|cosa essere|что это?
che cosa||что
un po'|un po'|немного · чуть-чуть
po'|poco|немного
allora||тогда · итак · ну
magari||может быть · хорошо бы
bene||хорошо
male||плохо · боль
poco||мало · немного
tanto||много · так
tutto||всё · весь
niente||ничего
nulla||ничего
ancora||ещё · всё ещё
ora||сейчас · час
prima||раньше · сначала
solo||только · один
proprio||именно · собственный
stasera|stasera|сегодня вечером
neanche|neanche|даже не · тоже не
certo||конечно · уверенный
sicuro||уверенный · безопасный
vero||правда · настоящий
dai||давай! · из
beh|beh|ну
boh|boh|не знаю (разг.)
ciao||привет · пока
buongiorno||добрый день · доброе утро
ragazzo||парень · мальчик
ragazza||девушка · девочка
fortuna||удача · судьба
freddo||холодный · холод
caldo||жаркий · жара
gente||люди
paese||страна · посёлок
acqua||вода
cibo||еда
caffè||кофе · кафе
tavolo||стол
bagno||ванная · туалет
nome||имя
numero||число · номер
ragione||причина · правота
tipo||тип · парень (разг.) · вроде
sono|essere|есть · я есть
sei|essere|ты есть · шесть
siamo|essere|мы есть
siete|essere|вы есть
era|essere|был
erano|essere|были
stato|essere|был · государство
ho|avere|у меня есть · в прошедшем времени: я
hai|avere|у тебя есть · в прошедшем времени: ты
ha|avere|у него есть · в прошедшем времени: он, она
abbiamo|avere|у нас есть · в прошедшем времени: мы
avete|avere|у вас есть · в прошедшем времени: вы
hanno|avere|у них есть · в прошедшем времени: они
voglio|volere|хочу
vuoi|volere|хочешь
vuole|volere|хочет
vogliamo|volere|хотим
vogliono|volere|хотят
vorrei|volere|я хотел бы
posso|potere|могу
puoi|potere|можешь
può|potere|может
possiamo|potere|можем
devo|dovere|должен
devi|dovere|ты должен
deve|dovere|он должен
dobbiamo|dovere|мы должны
vado|andare|иду · еду
vai|andare|идёшь · едешь
va|andare|идёт · едет
andiamo|andare|идём · пойдём
vanno|andare|идут · едут
andato|andare|ушёл · поехал
faccio|fare|делаю
fai|fare|делаешь
fa|fare|делает · тому назад
facciamo|fare|делаем
fanno|fare|делают
dico|dire|говорю
dici|dire|говоришь
dice|dire|говорит
detto|dire|сказал · сказанный
so|sapere|знаю
sai|sapere|знаешь
sa|sapere|знает
sappiamo|sapere|знаем
vedo|vedere|вижу
vedi|vedere|видишь
visto|vedere|видел · увиденный
credo|credere|думаю, полагаю · верю
penso|pensare|думаю
pensare||думать
sento|sentire|чувствую · слышу
piace|piacere|нравится
piacciono|piacere|нравятся
sembra|sembrare|кажется
manca|mancare|не хватает
venuto|venire|пришёл
messo|mettere|положил · поставленный
preso|prendere|взял
sentire||слышать · чувствовать
ho fame|avere fame|я хочу есть
hai fame|avere fame|ты хочешь есть
ho sete|avere sete|я хочу пить
hai sete|avere sete|ты хочешь пить
ho sonno|avere sonno|я хочу спать
hai sonno|avere sonno|ты хочешь спать
ho freddo|avere freddo|мне холодно
hai freddo|avere freddo|тебе холодно
ho caldo|avere caldo|мне жарко
hai caldo|avere caldo|тебе жарко
ho paura|avere paura|я боюсь
hai paura|avere paura|ты боишься
ho fretta|avere fretta|я спешу
ho ragione|avere ragione|я прав
hai ragione|avere ragione|ты прав
ha ragione|avere ragione|он прав · она права
ho bisogno di|avere bisogno di|мне нужно
hai bisogno di|avere bisogno di|тебе нужно
ha bisogno di|avere bisogno di|ему нужно · ей нужно
abbiamo bisogno di|avere bisogno di|нам нужно
ho voglia di|avere voglia di|мне хочется
hai voglia di|avere voglia di|тебе хочется
non ne ho voglia|avere voglia|мне не хочется
non ne ho idea|non avere idea|понятия не имею
non ho idea|non avere idea|понятия не имею
ha senso|avere senso|в этом есть смысл
non ha senso|avere senso|это бессмысленно
ho mal di testa|avere mal di testa|у меня болит голова
sono d'accordo|essere d'accordo|я согласен · они согласны
sei d'accordo|essere d'accordo|ты согласен
siamo d'accordo|essere d'accordo|мы согласны
sono in ritardo|essere in ritardo|я опаздываю · они опаздывают
siamo in ritardo|essere in ritardo|мы опаздываем
c'è bisogno di|esserci bisogno di|нужно
non c'è bisogno|esserci bisogno|не нужно
non c'è problema||без проблем
non c'è di che||не за что
che c'è||что такое
come mai||почему · как так
come va||как дела
ce l'ho|avere|у меня есть
ce l'hai|avere|у тебя есть
ce l'ha|avere|у него есть · у неё есть
ce l'abbiamo|avere|у нас есть
ce l'avete|avere|у вас есть
ce l'hanno|avere|у них есть
ce l'avevo|avere|у меня было
ce l'ho con te|avercela con|я на тебя злюсь
ce l'hai con me|avercela con|ты на меня злишься · ты мне это говоришь
ce la faccio|farcela|я справлюсь · я успею
ce la fai|farcela|ты справишься · ты успеешь
ce la facciamo|farcela|мы справимся · мы успеем
non ce la faccio|farcela|я не справлюсь · я больше не могу
ce l'ho fatta|farcela|у меня получилось
ce l'hai fatta|farcela|у тебя получилось
ce l'abbiamo fatta|farcela|у нас получилось
ci vuole|volerci|нужно · потребуется
ci vogliono|volerci|нужны · потребуются
non c'entra|entrarci|это ни при чём
non c'entro|entrarci|я ни при чём
che c'entra|entrarci|при чём тут это
me ne vado|andarsene|я ухожу
andiamocene|andarsene|пойдём отсюда
mi va|andare|мне хочется · мне подходит
ti va|andare|хочешь · тебе подходит
non mi va|andare|мне не хочется
mi dispiace|dispiacere|мне жаль · извини
ho fatto|fare|я сделал
hai fatto|fare|ты сделал
ha fatto|fare|сделал · сделала
abbiamo fatto|fare|мы сделали
avete fatto|fare|вы сделали
hanno fatto|fare|они сделали
ho detto|dire|я сказал
hai detto|dire|ты сказал
ha detto|dire|сказал · сказала
abbiamo detto|dire|мы сказали
ho visto|vedere|я видел · я увидел
hai visto|vedere|ты видел · ты увидел
ha visto|vedere|видел · видела
abbiamo visto|vedere|мы видели
ho capito|capire|я понял
hai capito|capire|ты понял
ha capito|capire|понял · поняла
ho sentito|sentire|я слышал · я почувствовал
hai sentito|sentire|ты слышал · ты почувствовал
ho preso|prendere|я взял
hai preso|prendere|ты взял
ho trovato|trovare|я нашёл
ho pensato|pensare|я подумал
ho chiesto|chiedere|я спросил · я попросил
ho finito|finire|я закончил
ho perso|perdere|я потерял · я проиграл
ho mangiato|mangiare|я поел
hai mangiato|mangiare|ты поел
ho provato|provare|я попробовал
ho dimenticato|dimenticare|я забыл
ho sbagliato|sbagliare|я ошибся
sono andato|andare|я пошёл · я поехал
sono andata|andare|я пошла · я поехала
sei andato|andare|ты пошёл · ты поехал
sei andata|andare|ты пошла · ты поехала
siamo andati|andare|мы пошли · мы поехали
sono andati|andare|они пошли · они поехали
sono stato|essere|я был
sono stata|essere|я была
sei stato|essere|ты был
sei stata|essere|ты была
è stato|essere|был · это было
è stata|essere|была · это было
siamo stati|essere|мы были
sono stati|essere|они были
sono arrivato|arrivare|я пришёл · я приехал
sono arrivata|arrivare|я пришла · я приехала
è arrivato|arrivare|он пришёл · он приехал
siamo arrivati|arrivare|мы пришли · мы приехали
sono tornato|tornare|я вернулся
sono tornata|tornare|я вернулась
sono venuto|venire|я пришёл · я приехал
cos'è successo|succedere|что случилось
com'è andata|andare|как всё прошло
devo andare|dovere andare|мне пора · мне надо идти
dobbiamo andare|dovere andare|нам пора · нам надо идти
dovete|dovere|вам нужно · вы должны
devono|dovere|им нужно · они должны
dovrei|dovere|мне стоит · мне следовало бы
dovresti|dovere|тебе стоит · тебе следовало бы
dovrebbe|dovere|ему стоит · ей стоит
dovremmo|dovere|нам стоит · нам следовало бы
dovreste|dovere|вам стоит · вам следовало бы
dovrebbero|dovere|им стоит · они должны
dovevo|dovere|мне надо было
dovevi|dovere|тебе надо было
doveva|dovere|ему надо было · ей надо было
dovevamo|dovere|нам надо было
dovevate|dovere|вам надо было
dovevano|dovere|им надо было
dovrò|dovere|мне придётся
dovrai|dovere|тебе придётся
dovrà|dovere|ему придётся · ей придётся
dovremo|dovere|нам придётся
ho dovuto|dovere|мне пришлось
abbiamo dovuto|dovere|нам пришлось
comunque|comunque|в любом случае · всё равно
anzi|anzi|даже наоборот · вернее
eppure|eppure|и всё же
siccome|siccome|так как
altrimenti|altrimenti|иначе
sennò|sennò|а то · иначе
casomai|casomai|если что · в крайнем случае
intanto|intanto|тем временем · пока что
pure|pure|тоже · даже
appunto|appunto|вот именно · как раз
mica|mica|вовсе не · разве
nemmeno|nemmeno|даже не · тоже не
neppure|neppure|даже не · тоже не
addirittura|addirittura|даже · аж
persino|persino|даже
ovviamente|ovviamente|конечно · само собой
sicuramente|sicuramente|точно · наверняка
finalmente|finalmente|наконец-то
veramente|veramente|правда · на самом деле
finora|finora|до сих пор
dopodiché|dopodiché|после этого
chissà|chissà|кто знает
diciamo|dire|скажем · мы говорим
esatto|esatto|именно · верно
vabbè|vabbè|ну ладно (разг.)
in realtà||на самом деле
in effetti||действительно · и правда
alla fine||в итоге · в конце
tra l'altro||кстати · помимо прочего
a proposito||кстати
per esempio||например
o meglio||точнее
vale a dire||то есть
in poche parole||короче говоря
può darsi|darsi|может быть
meno male||как хорошо · слава богу
per caso||случайно
di solito||обычно
ogni tanto||иногда · время от времени
più o meno||более или менее · примерно
a volte||иногда
basta|bastare|хватит · достаточно
aspetta|aspettare|подожди · ждёт
senti|sentire|послушай · слышишь
guarda|guardare|смотри · смотрит
dimmi|dire|скажи мне
scusami|scusare|извини меня
figurati|figurarsi|да что ты · не за что
eccomi||вот и я
capisco|capire|понимаю
capisci|capire|понимаешь
vediamo|vedere|посмотрим · мы видим
spesso|spesso|часто
potrei|potere|я мог бы
potresti|potere|ты мог бы
potrebbe|potere|мог бы · могла бы
potremmo|potere|мы могли бы
""",
'pt':"""
obrigado|obrigado|спасибо
obrigada|obrigado|спасибо
muito obrigado|obrigado|большое спасибо
muito obrigada|obrigado|большое спасибо
de nada||не за что · пожалуйста
por favor||пожалуйста
olá||привет · здравствуйте
oi||привет
tchau||пока
bom dia||доброе утро · добрый день
boa tarde||добрый день · добрый вечер
boa noite||добрый вечер · спокойной ночи
tudo bem||всё хорошо · как дела?
tudo bom||всё хорошо · как дела?
com licença||извините · разрешите
desculpa||извини · прости
desculpe||извините · простите
você|você|ты · вы (вежливое обращение к одному человеку)
vocês|você|вы (обращение к нескольким людям)
a gente|a gente|мы (разговорное) · люди
né||не так ли?
tá|estar|находится · ладно
tô|estar|я есть · я нахожусь (разговорное estou)
pra|para|для · в · к (разговорное para)
cadê||где? (разговорное)
mal||плохо · едва
tanto||столько · так
cedo||рано
tarde||поздно · день (после полудня)
antes||раньше · до
mesmo||действительно · тот же
claro||конечно · светлый
certo||правильно · уверенный
pouco||мало · немного
favor|favor|одолжение · услуга
bonito||красивый
bonita|bonito|красивая
cansado|cansado|усталый
sorte||удача · судьба
rapaz||парень
moça||девушка
cara||парень (разг.) · лицо
amigo||друг
dia||день
comida||еда
café||кофе · кафе
carro||машина
trem|trem|поезд
celular||мобильный телефон
filme||фильм
banheiro||туалет · ванная
nome||имя
número||число · номер
ideia||идея
parte||часть
sou|ser|я есть
é|ser|есть · является
somos|ser|мы есть
são|ser|есть · являются
era|ser|был
foi|ser|был · пошёл
fui|ir|я пошёл · я был
estou|estar|я (нахожусь) · есть
está|estar|находится · есть
estamos|estar|мы (находимся) · есть
estava|estar|был · находился
tenho|ter|у меня есть
tem|ter|есть · имеет
temos|ter|у нас есть
têm|ter|у них есть
tinha|ter|было · имел
quero|querer|хочу
quer|querer|хочет
queremos|querer|хотим
posso|poder|могу
pode|poder|может
podemos|poder|можем
poder||мочь · власть
vou|ir|иду · еду
vai|ir|идёт · едет
vamos|ir|идём · пойдём
vão|ir|идут · едут
ido|ir|ушёл
faço|fazer|делаю
faz|fazer|делает · прошло
faz tempo||давно
fazemos|fazer|делаем
fez|fazer|сделал
fiz|fazer|я сделал
digo|dizer|говорю
diz|dizer|говорит
disse|dizer|сказал
dito|dizer|сказанный
dizer||сказать · говорить
sei|saber|знаю
sabe|saber|знает
sabemos|saber|знаем
vejo|ver|вижу
vê|ver|видит
visto|ver|увиденный · виза
acho|achar|думаю, полагаю · нахожу
acha|achar|думает · находит
achar||думать, полагать · находить
penso|pensar|думаю
sinto|sentir|чувствую
gosto|gostar|мне нравится · вкус
gosta|gostar|нравится
parece|parecer|кажется · похоже
falta|faltar|не хватает · отсутствие
tomar||пить · брать
levar||нести · везти
chegar||приходить · приезжать
saber||знать
conhecer||знать · познакомиться
procurar|procurar|искать
comprar||купить · покупать
ficar||оставаться · становиться
mudar||менять · переезжать
a gente se vê||увидимся
a gente se fala||ещё поговорим · созвонимся
a gente tem que|ter que|нам надо
tá bom|estar bom|ладно · пойдёт
tá certo|estar certo|всё верно · договорились
tá de brincadeira|estar de brincadeira|ты шутишь?
tá na hora|estar na hora|уже пора
tava|estar|был (разг.) · была
tavam|estar|были (разг.)
cê|você|ты (разг.)
cês|vocês|вы (разг.)
ter que||быть вынужденным
tenho que|ter que|мне надо
tem que|ter que|надо · приходится
temos que|ter que|нам надо
têm que|ter que|им надо · вам надо
tinha que|ter que|надо было
tive que|ter que|мне пришлось
teve que|ter que|пришлось
tivemos que|ter que|нам пришлось
tiveram que|ter que|им пришлось · вам пришлось
vou ter que|ter que|мне придётся
vai ter que|ter que|придётся
vamos ter que|ter que|нам придётся
tô com fome|estar com fome|хочу есть
tô com sede|estar com sede|хочу пить
tô com sono|estar com sono|хочу спать
tô com frio|estar com frio|мне холодно
tô com calor|estar com calor|мне жарко
tô com medo|estar com medo|мне страшно
tô com pressa|estar com pressa|я спешу
tô com saudade|estar com saudade|скучаю
tô com saudades|estar com saudade|скучаю
tô com vontade de|estar com vontade de|мне хочется
fica à vontade|ficar à vontade|чувствуй себя как дома · не стесняйся
fique à vontade|ficar à vontade|не стесняйтесь · будьте как дома
fica tranquilo|ficar tranquilo|не переживай · успокойся
fica tranquila|ficar tranquilo|не переживай · успокойся
fica de olho|ficar de olho|присмотри · следи
ficar de olho||присматривать · следить
fiquei sabendo|ficar sabendo|я узнал
ficou sabendo|ficar sabendo|узнал · узнала
fica pra próxima|ficar para a próxima|в другой раз
porque|porque|потому что · так как
por que||почему · зачем
pra quê|para quê|зачем
por quê||почему
o que||что · то, что
o quê||что
será que||неужели · интересно
só que||вот только · но
já que||раз уж · поскольку
assim que||как только
mesmo que||даже если
por isso||поэтому
por causa de||из-за
em vez de||вместо · вместо того чтобы
além disso||кроме того · к тому же
ou seja||то есть
quer dizer|querer dizer|то есть · значит
na verdade||на самом деле · вообще-то
pois é||вот именно · да уж
daí|daí|а потом · оттуда
enfim|enfim|в общем · наконец
apenas|apenas|только · всего лишь
mesmo assim||всё равно · тем не менее
ainda bem||хорошо, что · к счастью
pelo menos||хотя бы · по крайней мере
mais ou menos||примерно · так себе
com certeza||конечно · точно
às vezes||иногда
de vez em quando||время от времени
de repente||вдруг · может быть
por enquanto||пока что
daqui a pouco||скоро · через минутку
à tarde||днём · после обеда
à noite||вечером · ночью
todo mundo||все
toda hora||то и дело · постоянно
de jeito nenhum||ни за что · ни в коем случае
nada a ver||ни при чём · ничего общего
não tem jeito|não ter jeito|ничего не поделаешь
dá pra|dar para|можно · получится
não dá pra|não dar para|не получится · нельзя
deu certo|dar certo|получилось
deu errado|dar errado|не получилось
vale a pena|valer a pena|стоит того
tanto faz||без разницы · всё равно
sei lá||я без понятия · откуда я знаю
deixa pra lá|deixar para lá|забудь · неважно
vamos embora|ir embora|пойдём · поехали
vou embora|ir embora|я ухожу · я уезжаю
até mais||до встречи · пока
pera aí|espera aí|погоди (разг.)
fim de semana||выходные
café da manhã||завтрак
tomar banho||принять душ · искупаться
tomar cuidado||быть осторожным
fomos|ir|мы были · мы пошли
foram|ir|были · пошли
eram|ser|были
estavam|estar|были · находились
estive|estar|я был · я побывал
tive|ter|у меня было
teve|ter|было · у него было
tivemos|ter|у нас было
queria|querer|хотел · хотелось бы
quis|querer|захотел · захотела
podia|poder|мог · можно было
pude|poder|я смог
consegui|conseguir|у меня получилось · я смог
precisava|precisar|нужно было
fizeram|fazer|сделали
fazia|fazer|делал · делала
falei|falar|я сказал · я говорил
falou|falar|сказал · говорил
falaram|falar|сказали · говорили
disseram|dizer|сказали
sabia|saber|знал · знала
soube|saber|узнал · узнала
achei|achar|я подумал · я нашёл
achou|achar|подумал · нашёл
achava|achar|думал · считал
vi|ver|я видел · я увидел
viu|ver|видел · увидел
vimos|ver|мы видели · мы увидели
ouvi|ouvir|я слышал · я услышал
entendi|entender|я понял
entendeu|entender|понял · поняла
gostei|gostar|мне понравилось
gostou|gostar|понравилось
dei|dar|я дал
deu|dar|дал · получилось
fiquei|ficar|я остался · я стал
ficou|ficar|остался · стал
aconteceu|acontecer|случилось · произошло
cheguei|chegar|я пришёл · я приехал
chegou|chegar|пришёл · приехал
saiu|sair|вышел · ушёл
vim|vir|я пришёл · я приехал
veio|vir|пришёл · приехал
ia|ir|собирался · шёл
pensei|pensar|я подумал
peguei|pegar|я взял · я поймал
pegou|pegar|взял · поймал
começou|começar|начал · началось
acabou|acabar|закончилось · закончил
esqueci|esquecer|я забыл
pro|para o|для (разг.) · в
ué|ué|как так? (разг.) · ну и ну
eita|eita|ого (разг.) · ух ты
opa|opa|опа (разг.) · привет
bora|bora|пошли (разг.) · давай
valeu|valer|спасибо (разг.) · стоило
legal|legal|классно (разг.) · законный
bacana|bacana|классный (разг.) · здорово
demais|demais|слишком · очень
galera|galera|ребята (разг.) · компания
mano|mano|братан (разг.) · брат
pessoal|pessoal|ребята · личный
grana|grana|деньги (разг.)
garota|garota|девушка · девочка
namorado|namorado|парень · возлюбленный
namorada|namorada|девушка · возлюбленная
olha|olhar|смотри · смотрит
falo|falar|я говорю
fala|falar|говорит · говори
preciso|precisar|мне нужно · точный
precisa|precisar|нужно · нуждается
dá|dar|даёт · можно
vem|vir|приходит · иди сюда
fica|ficar|остаётся · находится
alô|alô|алло
parabéns|parabéns|поздравляю · молодец
prazer|prazer|очень приятно · удовольствие
exatamente|exatamente|именно · точно
ruim|ruim|плохой · плохо
coisas|coisa|вещи · дела
pessoas|pessoa|люди
anos|ano|годы · лет
dias|dia|дни · дней
horas|hora|часы · часов
amigos|amigo|друзья
crianças|criança|дети
mensagem|mensagem|сообщение
cartão|cartão|карта · карточка
conta|conta|счёт · учётная запись
reais|real|реалов · настоящие
bairro|bairro|район
aula|aula|урок · занятие
faculdade|faculdade|вуз · факультет
lanche|lanche|перекус · бутерброд
feijão|feijão|фасоль
vontade|vontade|желание · воля
calor|calor|жара · тепло
negócio|negócio|дело · штука
cuidado|cuidado|осторожно · забота
combinado|combinado|договорились · согласовано
""",
}

FORMS={
'en':"""
be|am is are was were been being|
have|has had having|
do|does did done doing|
go|goes went gone going|
say|says said saying|
get|gets got gotten getting|
make|makes made making|
know|knows knew known knowing|
think|thinks thought thinking|
take|takes took taken taking|
see|sees saw seen seeing|
come|comes came coming|
give|gives gave given giving|
find|finds found finding|
tell|tells told telling|
feel|feels felt feeling|
leave|leaves left leaving|
child|children|
man|men|
woman|women|
person|people|
""",
'it':"""
essere|sono sei è siamo siete ero eri era eravamo eravate erano fui fosti fu fummo foste furono sarò sarai sarà saremo sarete saranno sarei saresti sarebbe saremmo sareste sarebbero sia siano fossi fosse fossimo fossero stato stata stati state essendo sii|
avere|ho hai ha abbiamo avete hanno avevo avevi aveva avevamo avevate avevano ebbi avesti ebbe avemmo aveste ebbero avrò avrai avrà avremo avrete avranno avrei avresti avrebbe avremmo avreste avrebbero abbia abbiano avessi avesse avuto avuta avendo|
andare|vado vai va andiamo andate vanno andavo andava andai andò andarono andrò andrai andrà andremo andranno andrei andrebbe vada vadano andato andata andati andate andando|
fare|faccio fai fa facciamo fate fanno facevo faceva facevano feci fece fecero farò farai farà faremo faranno farei farebbe faccia facciano fatto fatta fatti fatte facendo|
dire|dico dici dice diciamo dite dicono dicevo diceva dicevano dissi disse dissero dirò dirai dirà direi direbbe dica dicano detto detta detti dette dicendo|
stare|sto stai sta stiamo state stanno stavo stava stavano stetti stette stettero starò starà starei starebbe stia stiano stato stando|
dare|do dai dà diamo date danno davo dava diedi diede dettero darò darà darei darebbe dia diano dato data dando|
venire|vengo vieni viene veniamo venite vengono venivo veniva venni venne vennero verrò verrai verrà verremo verranno verrei verrebbe venga vengano venuto venuta venuti venendo|
potere|posso puoi può possiamo potete possono potevo poteva potevano potei poté potrò potrai potrà potremo potranno potrei potresti potrebbe potremmo potrebbero possa possano potuto|
volere|voglio vuoi vuole vogliamo volete vogliono volevo voleva volevano volli volle vorrò vorrai vorrà vorrei vorresti vorrebbe vorremmo vorrebbero voglia vogliano voluto|
dovere|devo devi deve dobbiamo dovete devono dovevo doveva dovevano dovrò dovrai dovrà dovrei dovresti dovrebbe dovremmo dovrebbero debba debbano dovuto|
sapere|so sai sa sappiamo sapete sanno sapevo sapeva sapevano seppi seppe saprò saprai saprà saprei saprebbe sappia sappiano saputo|
uscire|esco esci esce usciamo uscite escono uscivo usciva uscii uscì uscirò esca escano uscito uscita|
bere|bevo bevi beve beviamo bevete bevono bevevo beveva bevvi bevve berrò berrei beva bevuto bevendo|
tenere|tengo tieni tiene teniamo tenete tengono tenni tenne terrò terrei tenga tengano tenuto|
rimanere|rimango rimani rimane rimaniamo rimangono rimasi rimase rimarrò rimarrei rimanga rimasto rimasta|
vedere|vedo vedi vede vediamo vedete vedono vidi vide videro vedrò vedrai vedrà vedrei veda visto vista visti viste|
prendere|presi prese presero preso presa presi prese|
mettere|misi mise misero messo messa|
scrivere|scrissi scrisse scritto scritta|
leggere|lessi lesse letto letta|
chiudere|chiusi chiuse chiuso chiusa|
aprire|aperto aperta|
vivere|vissi visse vissuto vivrò vivrei|
nascere|nacqui nacque nato nata nati|
morire|muoio muori muore muoiono morto morta|
piacere|piaccio piace piacciono piacque piaciuto piaciuta piaccia|
conoscere|conobbi conobbe conosciuto conosciuta|
""",
'pt':"""
ser|sou és é somos sois são era eras éramos eram fui foste foi fomos foram serei serás será seremos serão seria seríamos seriam seja sejas sejamos sejam fosse fosses fôssemos fossem for formos forem sido sendo|
estar|estou estás está estamos estão estava estavas estávamos estavam estive estiveste esteve estivemos estiveram estarei estará estaremos estarão estaria esteja estejam estivesse estivessem estiver estiverem estado estando|
ter|tenho tens tem temos têm tinha tinhas tínhamos tinham tive tiveste teve tivemos tiveram terei terá teremos terão teria teríamos teriam tenha tenhas tenhamos tenham tivesse tivessem tiver tiverem tido tendo|
ir|vou vais vai vamos ides vão ia ias íamos iam fui foste foi fomos foram irei irá iremos irão iria vá vás vamos vão fosse for indo ido|
fazer|faço fazes faz fazemos fazem fazia fazíamos faziam fiz fizeste fez fizemos fizeram farei farás fará faremos farão faria faríamos fariam faça faças façamos façam fizesse fizer feito feita feitos feitas fazendo|
poder|posso podes pode podemos podem podia podíamos podiam pude pudeste pôde pudemos puderam poderei poderá poderia possa possas possamos possam pudesse puder podido podendo|
dizer|digo dizes diz dizemos dizem dizia dizíamos diziam disse disseste dissemos disseram direi dirá diremos dirão diria diga digas digamos digam dissesse disser dito dita ditos ditas dizendo|
dar|dou dás dá damos dão dava davam dei deste deu demos deram darei dará daria dê dês demos deem desse der dado dada dando|
ver|vejo vês vê vemos veem via víamos viam vi viste viu vimos viram verei verá veria veja vejas vejamos vejam visse vir visto vista vistos vistas vendo|
vir|venho vens vem vimos vêm vinha vínhamos vinham vim vieste veio viemos vieram virei virá viria venha venham viesse vier vindo|
saber|sei sabes sabe sabemos sabem sabia sabíamos sabiam soube soubeste soubemos souberam saberei saberá saberia saiba saibas saibamos saibam soubesse souber sabido sabendo|
querer|quero queres quer queremos querem queria queríamos queriam quis quiseste quisemos quiseram quererei quererá quereria queira queiras queiramos queiram quisesse quiser querido querendo|
haver|há hei hás havemos hão havia houve haverá haveria haja hajam houvesse houver havido havendo|
pôr|ponho pões põe pomos põem punha punham pus pôs pusemos puseram porei porá poria ponha ponham pusesse puser posto posta postos postas pondo|
trazer|trago trazes traz trazemos trazem trazia trouxe trouxeste trouxemos trouxeram trarei trará traria traga tragam trouxesse trouxer trazido trazendo|
ler|leio lês lê lemos leem lia li leu leram lerei leria leia leiam lido lendo|
sair|saio sais sai saímos saem saía saíam saí saiu saíram sairei sairia saia saiam saído saindo|
ouvir|ouço ouves ouve ouvimos ouvem ouvia ouvi ouviu ouviram ouvirei ouviria ouça ouçam ouvido ouvindo|
pedir|peço pedes pede pedimos pedem pedia pedi pediu pediram pedirei peça peçam pedido pedindo|
dormir|durmo dormes dorme dormimos dormem dormia dormi dormiu dormiram durma durmam dormido dormindo|
perder|perco perdes perde perdemos perdem perdia perdi perdeu perderam perca percam perdido perdendo|
""",
}

def rows(text):
    return [r for r in text.splitlines() if r and not r.startswith('#')]

def enrich(items,lang='es'):
    seen=set()
    source=(ROOT/'Tools/context.txt').read_text() if lang=='es' else CONTEXT.get(lang,'')
    for row in rows(source):
        surface,lemma,gloss=row.split('|')
        assert surface==surface.lower().strip() and surface not in seen and len(surface.split())<=6
        assert gloss and len(gloss.split(' · ')[0])<=38
        seen.add(surface)
        old=items.get(surface,[surface,''])
        # A surname or a place must not follow an everyday word (bueno, not Bueno).
        if old[0][:1].isupper() and lemma[:1].islower():old=[lemma,'']
        senses=list(dict.fromkeys(gloss.split(' · ')+old[1].split(' · ')))
        if lang!='es':senses=distinct(senses)[:3]
        items[surface]=[lemma or old[0],' · '.join(x for x in senses if x)]
    return len(seen)

def distinct(senses):
    # "вы (вежливое ...)" and "вы", "добрый день!" and "добрый день" count as one sense.
    out,keys=[],set()
    for x in senses:
        k=re.sub(r'\([^()]*\)|[!?.,;:—-]',' ',x.lower()).split()
        k=' '.join(k)
        if x and k not in keys:keys.add(k);out.append(x)
    return out

if __name__=='__main__':
    lang=sys.argv[1] if len(sys.argv)>1 else 'es'
    path=ROOT/'Data'/'dict'/(lang+'-ru.json')
    items=json.loads(path.read_bytes())
    print(enrich(items,lang),'curated entries, total',len(items))
    path.write_text(json.dumps(items,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
