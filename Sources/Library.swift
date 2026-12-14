import Foundation

private struct ProblemInfo: Codable {
    let id: UUID
    let title: String
    let statement: String
    let inputDescription: String?
    let constraints: String?
    let outputDescription: String?
    let timeLimitSeconds: Double?
    let memoryLimitMB: Int?
    let order: Int
}

private struct Round: Codable {
    let id: UUID
    let number: Int
    let language: Language?
    let seconds: TimeInterval
    let wrong: Int
    let completed: Date?
    let sources: [Language]

    init(_ attempt: Attempt, number: Int) {
        id = attempt.id
        self.number = number
        language = attempt.language
        seconds = attempt.seconds
        wrong = attempt.wrong
        completed = attempt.completed
        sources = Language.allCases.filter { $0 == attempt.language || attempt.drafts[$0.rawValue] != nil }
    }

    func sourceFolder(in directory: URL) -> URL {
        directory.appendingPathComponent("solutions/\(number)", isDirectory: true)
    }

    func load(in directory: URL) throws -> Attempt {
        let location = sourceFolder(in: directory)
        try requireDirectory(location.deletingLastPathComponent())
        try requireDirectory(location)
        var drafts: [String: String] = [:]
        for source in sources {
            let file = location.appendingPathComponent(source.file)
            try requireRegularFile(file)
            drafts[source.rawValue] = try String(contentsOf: file, encoding: .utf8)
        }
        return Attempt(id: id, language: language, drafts: drafts, seconds: seconds,
                       wrong: wrong, completed: completed)
    }
}

// A completed current round already appears in the app's history. Store it once.
private struct Record: Codable {
    let current: Round
    let previous: [Round]

    init(_ problem: Problem) {
        let earlier = problem.history.filter { $0.id != problem.attempt.id }
        current = Round(problem.attempt, number: earlier.count + 1)
        previous = earlier.enumerated().map { Round($0.element, number: earlier.count - $0.offset) }
    }

    func validate() throws {
        let rounds = [current] + previous
        guard Set(rounds.map(\.id)).count == rounds.count,
              previous.allSatisfy({ $0.completed != nil }),
              rounds.enumerated().allSatisfy({ offset, round in
                  round.number == rounds.count - offset && (round.language.map { round.sources.contains($0) } ?? (round.completed == nil && round.sources.isEmpty))
                      && round.seconds >= 0 && round.seconds < Double(Int.max) && round.wrong >= 0
              }) else { throw CocoaError(.fileReadCorruptFile) }
    }
}

private func requireDirectory(_ url: URL) throws {
    let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard values.isDirectory == true && values.isSymbolicLink != true else {
        throw CocoaError(.fileReadCorruptFile)
    }
}

private func requireRegularFile(_ url: URL) throws {
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    guard values.isRegularFile == true && values.isSymbolicLink != true else {
        throw CocoaError(.fileReadCorruptFile)
    }
}

final class Library {
    let folder: URL
    private let legacyFile: URL?
    private let fm = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private struct Location {
        let directory: URL
        let order: Int
    }
    private var locations: [UUID: Location] = [:]
    private(set) var unreadable: [String] = []

    init(folder: URL, legacyFile: URL? = nil) {
        self.folder = folder
        self.legacyFile = legacyFile
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    static var local: Library {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Library(folder: documents.appendingPathComponent("CodeLoop/Problems", isDirectory: true),
                       legacyFile: support.appendingPathComponent("CodeLoop/problems.json"))
    }

    func directory(for id: UUID) -> URL? { locations[id]?.directory }

    private func name(for problem: Problem) -> String {
        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:\\"))
        let cleaned = problem.title.components(separatedBy: forbidden).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var title = ""
        for character in cleaned {
            guard (title + String(character)).decomposedStringWithCanonicalMapping.utf8.count <= 160 else { break }
            title.append(character)
        }
        return (title.isEmpty ? "문제" : title) + " - " + problem.id.uuidString.prefix(8)
    }

    private func decode<T: Decodable>(_ type: T.Type, at file: URL) throws -> T {
        try requireRegularFile(file)
        return try decoder.decode(type, from: Data(contentsOf: file))
    }

    private func load(_ dir: URL) throws -> (Problem, Int) {
        try requireDirectory(dir)
        let info = try decode(ProblemInfo.self, at: dir.appendingPathComponent("problem.json"))
        let examples = try decode([Example].self, at: dir.appendingPathComponent("testcases.json"))
        let record = try decode(Record.self, at: dir.appendingPathComponent("history.json"))
        try record.validate()
        let current = try record.current.load(in: dir)
        var history = try record.previous.map { try $0.load(in: dir) }
        if current.completed != nil { history.insert(current, at: 0) }
        let problem = Problem(id: info.id, title: info.title, statement: info.statement,
                              inputDescription: info.inputDescription,
                              constraints: info.constraints,
                              outputDescription: info.outputDescription,
                              timeLimitSeconds: info.timeLimitSeconds,
                              memoryLimitMB: info.memoryLimitMB,
                              examples: examples, attempt: current, history: history)
        guard problem.valid, Set(examples.map(\.id)).count == examples.count,
              info.order >= 0 && info.order < Int.max else { throw CocoaError(.fileReadCorruptFile) }
        return (problem, info.order)
    }

    func read() throws -> [Problem] {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let dirs = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                              options: .skipsHiddenFiles)
        locations = [:]
        unreadable = []
        var problems: [Problem] = []
        for dir in dirs {
            let hasInfo = fm.fileExists(atPath: dir.appendingPathComponent("problem.json").path)
            let hasHistory = fm.fileExists(atPath: dir.appendingPathComponent("history.json").path)
            guard hasInfo || hasHistory else { continue }
            do {
                let (problem, order) = try load(dir)
                guard locations[problem.id] == nil else { throw CocoaError(.fileReadCorruptFile) }
                locations[problem.id] = Location(directory: dir, order: order)
                problems.append(problem)
            } catch {
                unreadable.append(dir.lastPathComponent)
            }
        }
        if unreadable.isEmpty { try importLegacy(into: &problems) }
        return problems.sorted { (locations[$0.id]?.order ?? 0) > (locations[$1.id]?.order ?? 0) }
    }

    private func importLegacy(into problems: inout [Problem]) throws {
        let marker = folder.appendingPathComponent(".legacy-imported")
        guard !fm.fileExists(atPath: marker.path) else { return }
        let sources = [folder.appendingPathComponent("problems.json"), legacyFile].compactMap { $0 }
        for source in sources {
            let data: Data
            do { data = try Data(contentsOf: source) }
            catch CocoaError.fileReadNoSuchFile { continue }
            let old = try JSONDecoder().decode([Problem].self, from: data)
            guard Set(old.map(\.id)).count == old.count, old.allSatisfy(\.valid) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            // A restart after an interrupted import keeps folders already published.
            for problem in old.reversed() where locations[problem.id] == nil {
                try write(problem)
                problems.append(problem)
            }
            try Data("1\n".utf8).write(to: marker, options: .atomic)
            return
        }
    }

    private func put(_ data: Data, at file: URL) throws {
        if fm.fileExists(atPath: file.path) {
            try requireRegularFile(file)
            if try Data(contentsOf: file) == data { return }
        }
        try data.write(to: file, options: .atomic)
    }

    private func saveSources(_ attempt: Attempt, round: Round, in dir: URL) throws {
        let root = dir.appendingPathComponent("solutions", isDirectory: true)
        let location = round.sourceFolder(in: dir)
        for url in [root, location] {
            if !fm.fileExists(atPath: url.path) {
                try fm.createDirectory(at: url, withIntermediateDirectories: false)
            }
            try requireDirectory(url)
        }
        for source in round.sources {
            let code = attempt.drafts[source.rawValue] ?? ""
            try put(Data(code.utf8), at: location.appendingPathComponent(source.file))
        }
    }

    private func persist(_ problem: Problem, at dir: URL, order: Int, initial: Bool) throws {
        let record = Record(problem)
        try record.validate()
        let info = ProblemInfo(id: problem.id, title: problem.title, statement: problem.statement,
                              inputDescription: problem.inputDescription,
                              constraints: problem.constraints,
                              outputDescription: problem.outputDescription,
                              timeLimitSeconds: problem.timeLimitSeconds,
                              memoryLimitMB: problem.memoryLimitMB, order: order)
        if initial {
            let previous = problem.history.filter { $0.id != problem.attempt.id }
            for (attempt, round) in zip(previous, record.previous) {
                try saveSources(attempt, round: round, in: dir)
            }
        }
        try saveSources(problem.attempt, round: record.current, in: dir)
        try put(encoder.encode(info), at: dir.appendingPathComponent("problem.json"))
        try put(encoder.encode(problem.examples), at: dir.appendingPathComponent("testcases.json"))
        try put(encoder.encode(record), at: dir.appendingPathComponent("history.json"))
    }

    func write(_ problem: Problem) throws {
        guard problem.valid else { throw CocoaError(.fileWriteUnknown) }
        if let location = locations[problem.id] {
            try requireDirectory(location.directory)
            let file = location.directory.appendingPathComponent("problem.json")
            guard try decode(ProblemInfo.self, at: file).id == problem.id else {
                throw CocoaError(.fileWriteFileExists)
            }
            try persist(problem, at: location.directory, order: location.order, initial: false)
            return
        }

        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let order = (locations.values.map(\.order).max() ?? 0) + 1
        let base = name(for: problem)
        var dir = folder.appendingPathComponent(base, isDirectory: true)
        if fm.fileExists(atPath: dir.path) {
            dir = folder.appendingPathComponent(base + "-" + problem.id.uuidString, isDirectory: true)
        }
        let staging = folder.appendingPathComponent(".new-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }
        try persist(problem, at: staging, order: order, initial: true)
        try fm.moveItem(at: staging, to: dir)
        locations[problem.id] = Location(directory: dir, order: order)
    }
}
