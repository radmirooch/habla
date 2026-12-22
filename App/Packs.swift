import Foundation

// Language packs. Built-in files are described by Data/packs.json, user files by
// an index in the data folder. Clients never hard-code model names, sizes or hashes:
// the only built-in fallback is used when the manifest itself is missing.
struct PackManifest: Decodable {
    struct Model: Decodable {
        let id: String
        let engine: String
        let file: String
        var languages: [String]? = nil
        var license: String? = nil
        var required: Bool? = nil
    }
    struct Dictionary: Decodable {
        let id: String
        let from: String
        let to: String
        let file: String
        var name: String? = nil
        var entries: Int? = nil
        var license: String? = nil
        var source: String? = nil
    }
    struct Speech: Decodable {
        var apple: [String]? = nil
    }
    struct Language: Decodable {
        let code: String
        var name: String? = nil
        var native: String? = nil
        var model: String? = nil
        var dictionary: String? = nil
        var speech: Speech? = nil
        var features: [String]? = nil
    }
    var schema = 1
    var target = "ru"
    var models: [Model] = []
    var dictionaries: [Dictionary] = []
    var languages: [Language] = []
    var dialects: [Dictionary] = []

    enum CodingKeys: String, CodingKey { case schema, target, models, dictionaries, languages, dialects }
    init(schema:Int = 1,target:String = "ru",models:[Model],dictionaries:[Dictionary],languages:[Language]) {
        self.schema = schema; self.target = target; self.models = models
        self.dictionaries = dictionaries; self.languages = languages
    }
    // Unknown fields are ignored for forward compatibility.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        target = try c.decodeIfPresent(String.self, forKey: .target) ?? "ru"
        models = try c.decodeIfPresent([Model].self, forKey: .models) ?? []
        dictionaries = try c.decodeIfPresent([Dictionary].self, forKey: .dictionaries) ?? []
        dialects = try c.decodeIfPresent([Dictionary].self, forKey: .dialects) ?? []
        languages = try c.decodeIfPresent([Language].self, forKey: .languages) ?? []
    }

    static let file = "packs.json"
    // Only for a development folder without a manifest.
    static let fallback = PackManifest(
        models:[Model(id:"tinyasr",engine:"tinyasr",file:"en-es-it-pt.tzf",languages:["es"]),
                Model(id:"silero-vad",engine:"vad",file:"silero_vad.onnx",required:true)],
        dictionaries:[Dictionary(id:"es-ru",from:"es",to:"ru",file:"dict/es-ru.json")],
        languages:[Language(code:"es",name:"Испанский",native:"Español",model:"tinyasr",dictionary:"es-ru",
                            speech:Speech(apple:["es-ES","es-MX","es-AR"]),features:["grammar","phrasebook","regions"])])

    static func load(_ directory: URL) -> PackManifest {
        let url = directory.appendingPathComponent(file)
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(PackManifest.self, from: data),
              !manifest.languages.isEmpty else { return fallback }
        return manifest
    }
    func model(_ id: String?) -> Model? { models.first { $0.id == id } }
    var vad: Model? { models.first { $0.engine == "vad" } }
}

enum LanguageFeature: String {
    case grammar, phrasebook, regions
}

struct LanguagePack: Identifiable, Hashable {
    let code: String
    let name: String
    let native: String
    let features: Set<String>
    let appleLocales: [String]
    let model: URL?
    let customModel: Bool
    let dictionary: URL?
    let customDictionary: Bool
    var id: String { code }
    func has(_ feature: LanguageFeature) -> Bool { features.contains(feature.rawValue) }
    var title: String { native.isEmpty || native == name ? name : name + " · " + native }
    var short: String { code.uppercased() }

    static func displayName(_ code: String) -> String {
        let base = String(code.prefix { $0 != "-" && $0 != "_" })
        return Locale(identifier: "ru").localizedString(forLanguageCode: base)?.capitalized(with: Locale(identifier: "ru")) ?? code
    }
    // A name for prompts and labels in the genitive-free form: "испанский".
    var lowercaseName: String { name.lowercased(with: Locale(identifier: "ru")) }
}

// Data written by the app about imported files. Unknown fields are ignored.
struct UserPacks: Codable, Equatable {
    struct Model: Codable, Equatable, Identifiable {
        let file: String
        let name: String
        let languages: [String]
        let bytes: Int
        var id: String { file }
    }
    struct Dictionary: Codable, Equatable, Identifiable {
        let file: String
        let name: String
        let from: String
        let to: String
        let entries: Int
        var license: String? = nil
        var id: String { file }
    }
    var version = 1
    var preferredModels: [String:String]?
    var models: [Model] = []
    var dictionaries: [Dictionary] = []

    static func load(_ root: URL) -> UserPacks {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("Packs.json")),
              var packs = try? JSONDecoder().decode(UserPacks.self, from: data) else { return UserPacks() }
        // A file removed outside the app is no longer offered.
        let fm = FileManager.default
        packs.models.removeAll { !fm.fileExists(atPath: root.appendingPathComponent("Models/" + $0.file).path) }
        let models = packs.models
        packs.preferredModels = packs.preferredModels?.filter { code,file in
            models.contains { $0.file == file && $0.languages.contains(code) }
        }
        packs.dictionaries.removeAll { !fm.fileExists(atPath: root.appendingPathComponent("Dictionaries/" + $0.file).path) }
        return packs
    }
    func save(_ root: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: root.appendingPathComponent("Packs.json"), options: .atomic)
    }
}

struct PackCatalog {
    let resources: URL
    let userRoot: URL
    let manifest: PackManifest
    let user: UserPacks
    let languages: [LanguagePack]

    init(resources: URL, userRoot: URL, user: UserPacks) {
        self.resources = resources
        self.userRoot = userRoot
        self.user = user
        let manifest = PackManifest.load(resources)
        self.manifest = manifest
        var result = [LanguagePack]()
        var seen = Set<String>()
        func userModel(_ code: String) -> URL? {
            let choices = user.models.filter { $0.languages.contains(code) }
            let selected = choices.first { $0.file == user.preferredModels?[code] } ?? choices.first
            return selected.map { userRoot.appendingPathComponent("Models/" + $0.file) }
        }
        func userDictionary(_ code: String) -> URL? {
            user.dictionaries.last { $0.from == code && $0.to == manifest.target }.map { userRoot.appendingPathComponent("Dictionaries/" + $0.file) }
        }
        for item in manifest.languages where seen.insert(item.code).inserted {
            let builtModel = manifest.model(item.model).map { resources.appendingPathComponent($0.file) }
                .flatMap { FileManager.default.fileExists(atPath:$0.path) ? $0 : nil }
            let builtDictionary = manifest.dictionaries.first { $0.id == item.dictionary }.map { resources.appendingPathComponent($0.file) }
            let ownModel = builtModel == nil || user.preferredModels?[item.code] != nil ? userModel(item.code) : nil
            let ownDictionary = userDictionary(item.code)
            result.append(LanguagePack(code:item.code,name:item.name ?? LanguagePack.displayName(item.code),
                                       native:item.native ?? "",features:Set(item.features ?? []),
                                       appleLocales:item.speech?.apple ?? [],
                                       model:ownModel ?? builtModel,customModel:ownModel != nil,
                                       dictionary:ownDictionary ?? builtDictionary,customDictionary:ownDictionary != nil))
        }
        let extra = user.models.flatMap(\.languages) + user.dictionaries.map(\.from)
        for code in extra where seen.insert(code).inserted {
            let model = userModel(code), dictionary = userDictionary(code)
            result.append(LanguagePack(code:code,name:LanguagePack.displayName(code),native:"",features:[],appleLocales:[],
                                       model:model,customModel:model != nil,dictionary:dictionary,customDictionary:dictionary != nil))
        }
        languages = result
    }
    init(resources: URL) {
        self.init(resources: resources, userRoot: resources, user: UserPacks())
    }
    var vad: URL? { manifest.vad.map { resources.appendingPathComponent($0.file) } }
    func dialects(for code:String) -> [PackManifest.Dictionary] {
        manifest.dialects.filter { $0.from == code && $0.to == manifest.target }
    }
    func lexicon(_ code:String, dialect:String = "") -> Lexicon? {
        var result: Lexicon?
        if let id = manifest.languages.first(where:{ $0.code == code })?.dictionary,
           let d = manifest.dictionaries.first(where:{ $0.id == id }) {
            result = try? Lexicon(url:resources.appendingPathComponent(d.file),from:code,to:manifest.target)
        }
        if let d = dialects(for:code).first(where:{ $0.id == dialect }),
           let extra = try? Lexicon(url:resources.appendingPathComponent(d.file),from:code,to:d.to) {
            if result == nil { result = extra }
            else {
                for (key,pair) in extra.items {
                    var updated=pair
                    if !key.contains(" "),let base=result?.items[key]?.last {
                        var senses=[String]()
                        for part in (pair[1]+" · "+base).components(separatedBy:" · ") where !senses.contains(part) {
                            senses.append(part)
                        }
                        updated[1]=String(senses.prefix(3).joined(separator:" · ").prefix(600))
                    }
                    result?.items[key]=updated
                }
            }
            result?.overrides.formUnion(extra.items.keys)
        }
        for d in user.dictionaries where d.from == code && d.to == manifest.target {
            let url = userRoot.appendingPathComponent("Dictionaries/" + d.file)
            guard let extra = try? Lexicon(url:url,from:code,to:d.to) else { continue }
            if result == nil { result = extra }
            else { result?.items.merge(extra.items) { _, new in new } }
            result?.overrides.formUnion(extra.items.keys)
        }
        return result
    }
    func pack(_ code: String) -> LanguagePack? { languages.first { $0.code == code } }
}

// A bilingual word list. The built-in format is {"form":["lemma","meaning"]}.
// A user file wraps the same entries with its languages and licence.
struct Lexicon {
    var items: [String:[String]]
    var overrides = Set<String>()
    let from: String
    let to: String
    var name: String? = nil
    var license: String? = nil
    static let limit = 30 * 1024 * 1024

    enum Invalid: Error, LocalizedError {
        case tooLarge, format, language, empty
        var errorDescription: String? {
            switch self {
            case .tooLarge: return "Словарь больше 30 МБ."
            case .format: return "Файл не похож на словарь Habla. Нужен JSON с полями habla_dictionary, from, to и entries."
            case .language: return "Нужен словарь на русский язык и код исходного языка, например fr."
            case .empty: return "В словаре нет записей."
            }
        }
    }
    init(items: [String:[String]], from: String, to: String = "ru") {
        self.items = items; self.from = from; self.to = to
    }
    init(url: URL, from: String, to: String = "ru") throws {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Self.limit else { throw Invalid.tooLarge }
        self = try Self.parse(Data(contentsOf: url), from: from, to: to)
    }
    // Compatibility with the old tests and tools: built-in dictionary of a language.
    init(directory: URL, language: String = "es") throws {
        guard let url = PackCatalog(resources: directory).pack(language)?.dictionary else { throw Invalid.language }
        try self.init(url: url, from: language)
    }
    static func validCode(_ code: String) -> Bool {
        code.range(of: "^[a-z]{2,3}([_-][A-Za-z0-9]{2,8})*\\z", options: .regularExpression) != nil
    }
    static func parse(_ data: Data, from: String? = nil, to: String = "ru") throws -> Lexicon {
        guard data.count <= limit else { throw Invalid.tooLarge }
        if let plain = try? JSONDecoder().decode([String:[String]].self, from: data) {
            guard let from else { throw Invalid.format }
            return Lexicon(items: plain, from: from, to: to)
        }
        struct Pair: Decodable {
            let values:[String]
            init(from decoder:Decoder) throws {
                var c = try decoder.unkeyedContainer()
                values = [try c.decode(String.self),try c.decode(String.self)]
            }
        }
        struct Wrapped: Decodable {
            let habla_dictionary: Int
            let from: String
            let to: String
            let name: String?
            let license: String?
            let entries: [String:Pair]
        }
        guard let file = try? JSONDecoder().decode(Wrapped.self, from: data), file.habla_dictionary == 1 else { throw Invalid.format }
        guard validCode(file.from), from == nil || from == file.from, file.to == to else { throw Invalid.language }
        guard (file.name?.utf16.count ?? 0) <= 200, (file.license?.utf16.count ?? 0) <= 200,
              file.entries.count <= 3_000_000 else { throw Invalid.format }
        var items = [String:[String]]()
        items.reserveCapacity(file.entries.count)
        for (form, pair) in file.entries {
            let value = pair.values
            let key = form.lowercased().precomposedStringWithCanonicalMapping.split(whereSeparator:\.isWhitespace).joined(separator:" ")
            guard !key.isEmpty, key.utf16.count <= 120, value[0].utf16.count <= 200,
                  value[1].utf16.count <= 600, !value[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw Invalid.format }
            // «Lima» and «lima» are one form here: keep both meanings.
            if let old = items[key] {
                let all = old[1].components(separatedBy:" · ").contains(value[1]) ? old[1] : ([old[1],value[1]].sorted().joined(separator:" · "))
                guard all.utf16.count <= 600 else { throw Invalid.format }
                items[key] = [old[0],all]
                continue
            }
            items[key] = value
        }
        guard !items.isEmpty else { throw Invalid.empty }
        var result = Lexicon(items: items, from: file.from, to: file.to)
        result.name = file.name
        result.license = file.license.map { String($0.prefix(200)) }
        return result
    }
    // Keep in sync with Web/packs.js. Exact and personal entries have priority.
    func wordPair(_ raw:String) -> [String]? {
        if let pair=items[raw] { return pair }
        guard !raw.contains(" ") else { return nil }
        let key=raw.replacingOccurrences(of:"’",with:"'")
        if let pair=items[key] { return pair }
        let base:String, part:String
        switch from {
        case "en" where key.hasSuffix("'s"):
            base=String(key.dropLast(2))
            part="'s — принадлежность или is / has"
        case "it":
            let prefix=["l":"артикль","un":"артикль","d":"из, от, о","dell":"из, от, о","all":"к, в","nell":"в, на","sull":"на, о","dall":"из, от"]
            let pieces=key.components(separatedBy:"'")
            guard pieces.count==2, let gloss=prefix[pieces[0]],pieces[1].count>1,
                  let first=pieces[1].first,"aeiouàèéìòù".contains(first) else { return nil }
            base=pieces[1]
            part=pieces[0]+"' — "+gloss
        case "es","pt":
            var stem:String
            let end:String
            var suffix=["me":"меня, мне","te":"тебя, тебе","se":"себя, себе","nos":"нас, нам","lo":"его, это","la":"её","los":"их","las":"их"]
            if from=="es" {
                suffix.merge(["os":"вас, вам","le":"ему, ей","les":"им"]) { _,new in new }
                guard let e=suffix.keys.sorted(by:{$0.count>$1.count}).first(where:{key.hasSuffix($0)}) else { return nil }
                end=e
                stem=String(key.dropLast(e.count))
                guard ["ar","er","ir","ír","ándo","iéndo","yéndo"].contains(where:{stem.hasSuffix($0)}) else { return nil }
                if stem.hasSuffix("ándo") { stem=String(stem.dropLast(4))+"ando" }
                if stem.hasSuffix("éndo") { stem=String(stem.dropLast(4))+"endo" }
            } else {
                suffix.merge(["vos":"вас, вам","o":"его, это","a":"её","os":"их","as":"их","lhe":"ему, ей","lhes":"им"]) { _,new in new }
                guard let sep=key.lastIndex(of:"-") else { return nil }
                stem=String(key[..<sep])
                end=String(key[key.index(after:sep)...])
                if ["lo","la","los","las"].contains(end),let last=stem.last,
                   let restored=["á":"ar","ê":"er","i":"ir"][String(last)] {
                    stem=String(stem.dropLast())+restored
                }
            }
            guard let meaning=suffix[end],let lemma=items[stem]?.first,
                  ["ar","er","ir","ír"].contains(where:{lemma.hasSuffix($0)}) else { return nil }
            base=stem
            part=end+" — "+meaning
        default:return nil
        }
        guard let pair=items[base],let first=pair.last?.components(separatedBy:" · ").first else { return nil }
        return [pair[0],String((base+" — "+first+" · "+part).prefix(600))]
    }
    func lookup(_ line: String, at index: Int, source: UUID?) -> [Entry] {
        let original = line.split(whereSeparator: \.isWhitespace)
        let tokens = original.map { $0.trimmingCharacters(in: .punctuationCharacters) }
        guard tokens.indices.contains(index) else { return [] }
        var result: [Entry] = []
        for size in stride(from: min(6,tokens.count), through: 1, by: -1) {
            for start in max(0,index+1-size)...min(index,tokens.count-size) {
                if size > 1 && original[start..<start+size-1].contains(where:{ $0.last?.isPunctuation == true }) { continue }
                let raw = tokens[start..<start+size].joined(separator: " ")
                let key = raw.lowercased()
                guard !key.isEmpty, size == 1 || result.isEmpty else { continue }
                let pair = wordPair(key)
                if let pair, pair.count >= 2 {
                    result.append(Entry(word: raw, lemma: pair[0], meaning: pair[1], example: line, source: source, lang: from))
                } else if size == 1 {
                    result.append(Entry(word: raw, lemma: raw, meaning: "", example: line, source: source, lang: from))
                }
            }
        }
        return result
    }
}

enum PackImport {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }
    static let modelLimit = 300_000_000

    // Languages declared by a TinyASR model file. Loading also verifies the file.
    static func checkSize(_ model:URL) throws {
        let size = (try? model.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0, size <= modelLimit else { throw Failure("Файл модели пуст или больше 300 МБ.") }
    }
    static func languages(model: URL, vad: URL) throws -> [String] {
        try checkSize(model)
        let asr = try Data(contentsOf: model, options: .mappedIfSafe)
        let detector = try Data(contentsOf: vad, options: .mappedIfSafe)
        var error = [CChar](repeating: 0, count: 512)
        let pointer = asr.withUnsafeBytes { a in
            detector.withUnsafeBytes { b in
                tinyasr_load(a.bindMemory(to: UInt8.self).baseAddress, a.count, b.bindMemory(to: UInt8.self).baseAddress, b.count, &error, 512)
            }
        }
        guard let pointer else { throw Failure("Модель TinyASR не открылась. " + String(cString: error)) }
        defer { tinyasr_free(pointer) }
        let codes = (0..<tinyasr_lang_count(pointer)).compactMap { tinyasr_lang(pointer, $0).map { String(cString: $0) } }
        guard !codes.isEmpty else { throw Failure("В модели нет списка языков.") }
        return codes
    }
    private static func folder(_ root: URL, _ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return url
    }
    private static func safeName(_ url: URL, _ suffix: String) -> String {
        let base = url.deletingPathExtension().lastPathComponent.filter { $0.isLetter || $0.isNumber || "-_.".contains($0) }
        return (base.isEmpty ? "pack" : String(base.prefix(60))) + "-" + UUID().uuidString.prefix(8).lowercased() + "." + suffix
    }
    // Nothing is copied or registered until the file has been checked.
    static func model(_ source: URL, vad: URL, root: URL, packs: UserPacks) throws -> UserPacks {
        guard source.pathExtension.lowercased() == "tzf" else { throw Failure("Нужен файл модели TinyASR с расширением .tzf.") }
        let codes = try languages(model: source, vad: vad)
        let name = safeName(source, "tzf")
        let target = try folder(root, "Models").appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: target)
        var next = packs
        let bytes = (try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        next.models.append(.init(file: name, name: source.lastPathComponent, languages: codes, bytes: bytes))
        do { try next.save(root) } catch { try? FileManager.default.removeItem(at: target); throw error }
        return next
    }
    static func dictionary(_ source: URL, root: URL, packs: UserPacks) throws -> UserPacks {
        let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Lexicon.limit else { throw Lexicon.Invalid.tooLarge }
        let data = try Data(contentsOf: source)
        let lexicon = try Lexicon.parse(data)
        let name = safeName(source, "json")
        let target = try folder(root, "Dictionaries").appendingPathComponent(name)
        try data.write(to: target, options: .atomic)
        var next = packs
        next.dictionaries.append(.init(file: name, name: lexicon.name ?? source.lastPathComponent, from: lexicon.from,
                                       to: lexicon.to, entries: lexicon.items.count, license: lexicon.license))
        do { try next.save(root) } catch { try? FileManager.default.removeItem(at: target); throw error }
        return next
    }
    private static func removeFile(_ path:String,root:URL,packs:UserPacks,next:UserPacks) throws {
        let url = root.appendingPathComponent(path)
        guard path.split(separator:"/").count == 2, url.lastPathComponent != "..",
              try url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
            throw Failure("Не удалось подтвердить файл пакета.")
        }
        try next.save(root)
        do { try FileManager.default.removeItem(at:url) }
        catch {
            try packs.save(root)
            throw error
        }
    }
    static func remove(model file: String, root: URL, packs: UserPacks) throws -> UserPacks {
        var next = packs
        next.models.removeAll { $0.file == file }
        next.preferredModels = next.preferredModels?.filter { $0.value != file }
        try removeFile("Models/" + file,root:root,packs:packs,next:next)
        return next
    }
    static func remove(dictionary file: String, root: URL, packs: UserPacks) throws -> UserPacks {
        var next = packs
        next.dictionaries.removeAll { $0.file == file }
        try removeFile("Dictionaries/" + file,root:root,packs:packs,next:next)
        return next
    }
}
