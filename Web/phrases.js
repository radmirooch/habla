// A small, explicit phrasebook for offline replies. Never guess a sentence
// translation by concatenating unrelated dictionary senses.
const entries=[
 ['Общение','Повтори, пожалуйста','¿Podés repetir, por favor?'],
 ['Общение','Можно помедленнее?','¿Podés hablar más despacio?'],
 ['Общение','Я не понимаю','No entiendo.'],
 ['Общение','Я не понял','No entendí.'],
 ['Общение','Что это значит?','¿Qué significa eso?'],
 ['Общение','Как это сказать по-испански?','¿Cómo se dice esto en español?'],
 ['Общение','Можешь написать?','¿Me lo podés escribir?'],
 ['Общение','Я учу испанский','Estoy aprendiendo español.'],
 ['Общение','Я немного говорю по-испански','Hablo un poco de español.'],
 ['Общение','Секунду, пожалуйста','Un segundo, por favor.'],
 ['Общение','Я не знаю','No sé.'],
 ['Общение','Не знаю, где это','No sé dónde está.'],
 ['Общение','Можешь мне помочь?','¿Me podés ayudar?'],
 ['Общение','Можешь объяснить по-другому?','¿Me lo podés explicar de otra manera?'],
 ['Общение','Я понял, что ты был прав','Me di cuenta de que tenías razón.'],
 ['Общение','Ты прав','Tenés razón.'],
 ['Общение','Я согласен','Estoy de acuerdo.'],
 ['Общение','Я не согласен','No estoy de acuerdo.'],
 ['Общение','Я имел в виду другое','Quise decir otra cosa.'],
 ['Общение','Ничего страшного','No pasa nada.'],
 ['Общение','Я не расслышал','No te escuché bien.'],
 ['Встречи','Привет, как дела?','Hola, ¿cómo estás?'],
 ['Встречи','Как дела?','¿Cómo andás?'],
 ['Встречи','Всё хорошо, а у тебя?','Todo bien, ¿y vos?'],
 ['Встречи','Приятно познакомиться','Mucho gusto.'],
 ['Встречи','Как тебя зовут?','¿Cómo te llamás?'],
 ['Встречи','Откуда ты?','¿De dónde sos?'],
 ['Встречи','Сколько тебе лет?','¿Cuántos años tenés?'],
 ['Встречи','Хочешь выпить кофе?','¿Querés tomar un café?'],
 ['Встречи','У тебя есть время выпить кофе?','¿Tenés tiempo para tomar un café?'],
 ['Встречи','Во сколько встретимся?','¿A qué hora nos vemos?'],
 ['Встречи','Где встретимся?','¿Dónde nos encontramos?'],
 ['Встречи','Тебе удобно завтра?','¿Te viene bien mañana?'],
 ['Встречи','Я уже в пути','Ya estoy en camino.'],
 ['Встречи','Я немного опаздываю','Voy a llegar un poco tarde.'],
 ['Встречи','Я подожду тебя здесь','Te espero acá.'],
 ['Встречи','Я уже здесь','Ya estoy acá.'],
 ['Встречи','Сегодня не могу','Hoy no puedo.'],
 ['Встречи','Мне пора','Me tengo que ir.'],
 ['Встречи','До завтра','Hasta mañana.'],
 ['Встречи','Спишемся позже','Nos escribimos más tarde.'],
 ['В кафе','Счёт, пожалуйста','La cuenta, por favor.'],
 ['В кафе','Можно меню?','¿Me traés la carta?'],
 ['В кафе','Что посоветуешь?','¿Qué me recomendás?'],
 ['В кафе','Мне кофе с молоком, пожалуйста','Un café con leche, por favor.'],
 ['В кафе','Без сахара, пожалуйста','Sin azúcar, por favor.'],
 ['В кафе','Воду без газа, пожалуйста','Agua sin gas, por favor.'],
 ['В кафе','С собой, пожалуйста','Para llevar, por favor.'],
 ['В кафе','Столик на двоих, пожалуйста','Una mesa para dos, por favor.'],
 ['В кафе','Можно оплатить картой?','¿Puedo pagar con tarjeta?'],
 ['В кафе','Сколько стоит?','¿Cuánto cuesta?'],
 ['В кафе','Я хочу есть','Tengo hambre.'],
 ['В кафе','Я хочу пить','Tengo sed.'],
 ['В кафе','Очень вкусно','Está muy rico.'],
 ['В кафе','Большое спасибо','Muchas gracias.'],
 ['В городе','Где туалет?','¿Dónde está el baño?'],
 ['В городе','Как добраться до центра?','¿Cómo llego al centro?'],
 ['В городе','Это далеко?','¿Queda lejos?'],
 ['В городе','Где остановка автобуса?','¿Dónde está la parada del colectivo?'],
 ['В городе','Мне выходить здесь?','¿Me bajo acá?'],
 ['В городе','Остановись здесь, пожалуйста','Pará acá, por favor.'],
 ['В городе','Сколько времени займёт дорога?','¿Cuánto se tarda en llegar?'],
 ['В городе','Мне нужна помощь','Necesito ayuda.'],
 ['В городе','У меня нет наличных','No tengo efectivo.'],
 ['В городе','Можно заплатить переводом?','¿Puedo pagar por transferencia?'],
 ['В городе','Во сколько открывается?','¿A qué hora abre?'],
 ['В городе','Во сколько закрывается?','¿A qué hora cierra?'],
 ['В городе','Я ищу аптеку','Estoy buscando una farmacia.'],
 ['В городе','Не знаю, где я','No sé dónde estoy.']
]
const key=s=>s.toLowerCase().normalize('NFC').replace(/ё/g,'е').replace(/[^\p{L}\p{N}]+/gu,' ').trim()
const bySpanish=new Map(entries.map(([,ru,es])=>[key(es),ru]))
export const categories=[...new Set(entries.map(([group])=>group))]
export const translation=text=>bySpanish.get(key(text))
export function replies(query,category){
 const wanted=key(query)
 const terms=wanted.split(' ')
 const ranked=[]
 for(const [group,ru,es] of entries){
   if(!wanted&&group!==category)continue
   const a=key(ru),b=key(es)
   if(!terms.every(t=>a.includes(t)||b.includes(t)))continue
   const score=Number(a===wanted||b===wanted)*2+Number(a.startsWith(wanted)||b.startsWith(wanted))
   ranked.push({ru,es,score})
 }
 return ranked.sort((a,b)=>b.score-a.score)
}
