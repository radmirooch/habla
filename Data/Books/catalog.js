// Titles, file paths and byte sizes only. Download the selected text on demand.
window.hablaCatalog = [
  ["Don Quijote","Miguel de Cervantes","Don-Quijote_2000/master/2000-8.txt",2155394],
  ["Los entremeses","Miguel de Cervantes","Los-entremeses_57955/master/57955-8.txt",257524],
  ["Novelas ejemplares","Miguel de Cervantes","Novelas-ejemplares_61202/master/61202-0.txt",1095958],
  ["Marianela","Benito Pérez Galdós","Marianela_17340/master/17340-8.txt",319858],
  ["Misericordia","Benito Pérez Galdós","Misericordia_21831/master/21831-8.txt",509302],
  ["Tormento","Benito Pérez Galdós","Tormento_31465/master/31465-8.txt",507102],
  ["Miau","Benito Pérez Galdós","Miau_52392/master/52392-8.txt",588947],
  ["Tristana","Benito Pérez Galdós","Tristana_66979/master/66979-0.txt",335427],
  ["La desheredada","Benito Pérez Galdós","La-desheredada_25956/master/25956-8.txt",858313],
  ["Cuentos de amor","Emilia Pardo Bazán","Cuentos-de-amor_55514/master/55514-0.txt",413149],
  ["Dulce Dueño","Emilia Pardo Bazán","Dulce-Dueno_56044/master/56044-0.txt",432994],
  ["Una cristiana","Emilia Pardo Bazán","Una-Cristiana_60137/master/60137-0.txt",377255],
  ["La tribuna","Emilia Pardo Bazán","La-Tribuna_17491/master/17491-8.txt",410078],
  ["La sirena negra","Emilia Pardo Bazán","La-Sirena-Negra_51450/master/51450-8.txt",261226],
  ["Los pazos de Ulloa","Emilia Pardo Bazán","Los-pazos-de-Ulloa_18005/master/18005-8.txt",522646],
  ["Un viaje de novios","Emilia Pardo Bazán","Un-viaje-de-novios_17406/master/17406-8.txt",433804],
  ["El clavo","Pedro Antonio de Alarcón","El-clavo_67248/master/67248-0.txt",93053],
  ["Viajes por España","Pedro Antonio de Alarcón","Viajes-por-Espa-a_26314/master/26314-8.txt",438577],
  ["Novelas cortas","Pedro Antonio de Alarcón","Novelas-Cortas_15532/master/15532-8.txt",467704],
  ["La tía Tula","Miguel de Unamuno","La-T-a-TulaNovela_44358/master/44358-8.txt",197137],
  ["Abel Sánchez","Miguel de Unamuno","Abel-S-nchezUna-Historia-de-Pasi-n_44512/master/44512-8.txt",187783]
].map(([title,author,path,size],i)=>({
  id:'pg'+path.split('_').pop().split('/')[0],title,author,size,art:5+i%9,
  url:'https://raw.githubusercontent.com/GITenberg/'+path,
  encoding:path.endsWith('-8.txt')?'windows-1252':'utf-8'
}))

window.hablaCatalog.unshift(
  {id:'sur',title:'Las calles del sur',author:'Habla',art:0,level:'A2'},
  {id:'faro',title:'El faro',author:'Habla',art:1,level:'B1'},
  {id:'limon',title:'Un limón',author:'Habla',art:2,level:'A1'}
)
