#if VOICE_ENGINE
import SwiftUI
import AVFoundation
import Speech

struct VoiceRow:View {
    let role:Int
    let draft:Bool
    let verified:Bool
    let bubble:Bubble
    var readOnly = false
    let change:(Int)->Void
    @Environment(\.accessibilityReduceMotion) var reduced
    var name:String {
        switch role {
        case -2:return draft ? "Слушаю…" : "Определяю голос…"
        case 0:return verified ? "Я" : "Я · предположение"
        case 1...5:return "Собеседник \(role)"
        case 6:return "Собеседник"
        default:return "Голос не определён"
        }
    }
    var body:some View {
        VStack(alignment:role==0 ? .trailing : role<0 ? .center : .leading,spacing:3) {
            if draft || verified || readOnly {Text(name).font(.caption.bold())}
            else {
                Menu(name) {
                    Text("Изменить подпись. Для обучения подтверди фразу в истории.")
                    Button("Я"){change(0)}
                    ForEach(1...5,id:\.self){i in Button("Собеседник \(i)"){change(i)}}
                    Button("Не уверен"){change(-1)}
                }.menuStyle(.borderlessButton).fixedSize()
            }
            bubble
        }
        .containerRelativeFrame(.horizontal){length,_ in min(560,length*0.78)}
        .frame(maxWidth:.infinity,alignment:role==0 ? .trailing : role<0 ? .center : .leading)
        .animation(reduced ? nil : .easeInOut(duration:0.42),value:role)
    }
}

struct VoiceSetup:View {
    @EnvironmentObject var s:Session
    @Environment(\.dismiss) private var dismiss
    @State private var replacing=false
    @State private var rounds=6
    private var step:Int {vectors.count/2}
    private var checking:Bool {step==rounds-1}
    @State private var vectors=[[Float]]()
    @State private var job:Task<Void,Never>?
    @State private var progress=0.0
    @State private var message=""
    @State private var remove=false
    @State private var consent=false
    @State private var recording=false
    @State private var mic:Capture?
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Image(systemName:"waveform.circle.fill").font(.largeTitle).foregroundStyle(accentInk)
                Text("Мой голос").font(.title.bold())
                Spacer()
                Button("Готово"){dismiss()}.disabled(job != nil)
            }
            if s.owner == nil || replacing {
                Picker("Практика",selection:$rounds){
                    ForEach(Enrollment.rounds,id:\.self){n in Text("\(n/6) мин · \(n) шагов").tag(n)}
                }.pickerStyle(.segmented).disabled(job != nil || step>0)
                Text("Говори один в тихом месте по 10 секунд. Последний шаг проверяет голос отдельно. Если закончишь раньше, продолжай своими словами.").fixedSize(horizontal:false,vertical:true)
                Text("Сохраняется только числовой профиль на этом устройстве. Аудиофайлы не создаются.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Toggle("Разрешаю создать локальный профиль",isOn:$consent).disabled(job != nil)
                VStack(alignment:.leading,spacing:10){
                    Text("\(checking ? "Проверка" : "Образец") · \(step+1) из \(rounds)").font(.headline).foregroundStyle(accentInk)
                    Text(checking ? Enrollment.control : Enrollment.prompts[step]).font(.title2.weight(.medium)).fixedSize(horizontal:false,vertical:true)
                    ProgressView(value:(Double(step)+progress)/Double(rounds))
                }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(paper,in:RoundedRectangle(cornerRadius:16))
                if job == nil {
                    HStack{
                        Button(checking ? "Проверить голос" : "Произнести · 10 с",systemImage:"mic.fill"){start()}.buttonStyle(.borderedProminent).disabled(!consent)
                        if step>0 || replacing {Button(replacing ? "Оставить прежний профиль" : "Начать заново"){vectors=[];replacing=false;progress=0;message="";consent=false}}
                    }
                }else{
                    HStack{Text(recording ? "Слушаю · \(Int(ceil(10*(1-progress)))) с" : "Подготовка или проверка…");Spacer();Button("Отмена"){cancel()}}
                }
            }else{
                Label("Голосовой профиль на этом Mac",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                Toggle("Учёба с ИИ",isOn:$s.voiceStudy)
                Toggle("Определение своего голоса",isOn:$s.voiceMatching)
                Text("При двух включённых переключателях TinyASR показывает твою речь справа, до пяти собеседников слева. Короткие и спорные фразы остаются в центре. Разговаривайте по очереди.").fixedSize(horizontal:false,vertical:true)
                Text("Оба переключателя выключаются после выхода. Голоса собеседников сравниваются лишь в текущем разговоре. В истории остаются текст и подписи. Участники должны знать о распознавании.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Text("Проверяй автора в истории перед разбором. Облачная модель не вызывается.")
                if s.backend != .tiny {Button("Выбрать TinyASR"){s.backend = .tiny}}
                Button("Пройти знакомство заново"){replacing=true;consent=false;message=""}
                Button("Удалить профиль",role:.destructive){remove=true}
            }
            if !message.isEmpty {Text(message).foregroundStyle(coral)}
        }.padding(24).frame(width:500).fixedSize(horizontal:false,vertical:true)
        .interactiveDismissDisabled(job != nil)
        .onDisappear{cancel();vectors=[]}
        .alert("Удалить голосовой профиль?",isPresented:$remove){
            Button("Удалить",role:.destructive){do{try s.eraseOwner();vectors=[];consent=false;progress=0}catch{message=error.localizedDescription}}
            Button("Отмена",role:.cancel){}
        }message:{Text("История и подтверждённые задания останутся.")}
    }
    private func cancel(){job?.cancel();mic?.stop();mic=nil;recording=false}
    private func start(){
        guard consent,job==nil,s.phase == .idle else{return}
        progress=0;message=""
        job=Task { @MainActor in
            defer {mic?.stop();mic=nil;recording=false;job=nil}
            do {
                guard await AVCaptureDevice.requestAccess(for:.audio) else {throw Problem("Разреши микрофон для Habla Voices.")}
                try Task.checkCancellation()
                let input=Capture();mic=input
                try input.start();recording=true
                let deadline=Task { @MainActor in
                    try await Task.sleep(for:.seconds(13))
                    input.stop()
                }
                defer{deadline.cancel()}
                let converter=Converter(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!)
                var pcm=[Float]()
                for try await frame in input.channel.stream {
                    try Task.checkCancellation()
                    let b=try converter.convert(frame.buffer)
                    pcm.append(contentsOf:UnsafeBufferPointer(start:b.floatChannelData![0],count:Int(b.frameLength)))
                    progress=min(1,Double(pcm.count)/160000)
                    if pcm.count>=160000{break}
                }
                input.stop();recording=false;mic=nil
                try Task.checkCancellation()
                let url=s.modelURL
                let pair=try await Task.detached(priority:.userInitiated){[pcm] in try Enrollment.validated(pcm,url:url)}.value
                try Task.checkCancellation()
                if checking {
                    try s.installOwner(vectors,check:pair)
                    vectors=[];replacing=false;message="Проверка пройдена · оба фрагмента совпали с профилем."
                }else{
                    _ = try Enrollment.center(vectors+pair)
                    vectors+=pair
                }
                progress=0
            }catch is CancellationError {progress=0}
            catch {message=error.localizedDescription;progress=0}
        }
    }
}
#endif
