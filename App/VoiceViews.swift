#if VOICE_ENGINE
import SwiftUI
import AVFoundation
import Speech

struct VoiceRow:View {
    let role:Int
    let draft:Bool
    let verified:Bool
    // Named by the person. Without the tick it is a guess.
    var sure = false
    var several = true
    var joined = false
    let bubble:Bubble
    var readOnly = false
    let change:(Bool)->Void
    @Environment(\.accessibilityReduceMotion) var reduced
    var name:String {
        switch role {
        case -2:return draft ? "Слушаю…" : "Кто это?"
        case 0:return "Я"
        case 1...5:return several ? "Собеседник \(role)" : "Собеседник"
        case 6:return "Собеседник"
        default:return "Кто это?"
        }
    }
    private var title:String { sure && role>=0 ? name+" ✓" : name }
    private var spoken:String { role<0 ? name : name+(sure ? ", подтверждено" : ", предположение") }
    var body:some View {
        VStack(alignment:.leading,spacing:3) {
            if joined {EmptyView()}
            else if draft || verified || readOnly {Text(title).font(.caption.bold()).accessibilityLabel(spoken)}
            else {
                Menu(title) {
                    Button("Это я",systemImage:"person.fill"){change(true)}
                    Button("Это собеседник",systemImage:"person.wave.2"){change(false)}
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(spoken)
            }
            bubble
        }
        .containerRelativeFrame(.horizontal){length,_ in min(640,length*0.88)}
        .frame(maxWidth:.infinity,alignment:role==0 ? .trailing : .leading)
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
                Text("Кто говорит").font(.title.bold())
                Spacer()
                Button("Готово"){dismiss()}.disabled(job != nil)
            }
            if replacing {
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
                        if step>0 || replacing {Button("Отмена"){vectors=[];replacing=false;progress=0;message="";consent=false}}
                    }
                }else{
                    HStack{Text(recording ? "Слушаю · \(Int(ceil(10*(1-progress)))) с" : "Подготовка или проверка…");Spacer();Button("Отмена"){cancel()}}
                }
            }else{
                Text("Habla подписывает реплики в диалоге: твои справа, собеседника слева. Звук не сохраняется и не покидает Mac.").fixedSize(horizontal:false,vertical:true)
                Toggle("Подписывать реплики",isOn:$s.voiceMatching).toggleStyle(.switch)
                VStack(alignment:.leading,spacing:6){
                    Text("1. Начни разговор. Говорите по очереди.")
                    Text("2. Нажми на подпись над своей репликой и выбери «Это я».")
                    Text("3. Согласись запомнить голос, и в следующий раз Habla узнает тебя сама.")
                }.fixedSize(horizontal:false,vertical:true)
                Text("Функция пробная: короткие реплики, шум и похожие голоса она может перепутать. Участники разговора должны знать о распознавании. Для разбора ошибок автора подтверждаешь ты.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if s.backend != .tiny {Button("Выбрать TinyASR"){s.backend = .tiny}}
                Divider()
                Text("Мой голос").font(.headline)
                Text(s.owner == nil ? "Пока не запомнен." : "Запомнен на этом Mac.").foregroundStyle(.secondary)
                HStack {
                    Button(s.owner == nil ? "Записать образец · 1 минута" : "Записать образец заново",systemImage:"mic"){replacing=true;consent=false;message=""}
                    if s.owner != nil {Button("Забыть мой голос",role:.destructive){remove=true}}
                }
            }
            if !message.isEmpty {Text(message).foregroundStyle(coral)}
        }.padding(24).frame(width:500).fixedSize(horizontal:false,vertical:true)
        .interactiveDismissDisabled(job != nil)
        .onDisappear{cancel();vectors=[]}
        .alert("Забыть твой голос?",isPresented:$remove){
            Button("Забыть",role:.destructive){do{try s.forgetOwner();vectors=[];consent=false;progress=0}catch{message=error.localizedDescription}}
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
