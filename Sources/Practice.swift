import Foundation

enum Language: String, CaseIterable, Codable, Identifiable {
    case python = "Python", java = "Java", javascript = "JavaScript", c = "C"
    var id: String { rawValue }
    var file: String {
        switch self {
        case .python: return "main.py"
        case .java: return "Main.java"
        case .javascript: return "main.js"
        case .c: return "main.c"
        }
    }
    var hint: String {
        switch self {
        case .java: return "Main 클래스의 main 메서드에서 표준 입력을 읽어 주세요."
        case .javascript: return "Node.js 환경입니다. 표준 입력은 파일 디스크립터 0으로 읽을 수 있어요."
        case .python: return "표준 입력을 읽고 결과를 print로 출력하세요."
        case .c: return "C17 표준으로 컴파일합니다. main 함수에서 표준 입출력을 사용하세요."
        }
    }
}

struct Example: Codable, Identifiable, Equatable {
    var id = UUID()
    var input = ""
    var expected = ""
}

struct Attempt: Codable, Identifiable {
    var id = UUID()
    var language: Language?
    var drafts: [String: String] = [:]
    var seconds: TimeInterval = 0
    var wrong = 0
    var completed: Date?
    var code: String {
        get { language.flatMap { drafts[$0.rawValue] } ?? "" }
        set { if let language { drafts[language.rawValue] = newValue } }
    }
}

struct Problem: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var statement = ""
    var inputDescription: String?
    var constraints: String?
    var outputDescription: String?
    var timeLimitSeconds: Double?
    var memoryLimitMB: Int?
    var examples = [Example()]
    var attempt = Attempt()
    var history: [Attempt] = []
    var solved: Bool { attempt.completed != nil }
    var limitSummary: String {
        let time = timeLimitSeconds.map { $0.formatted(.number.precision(.significantDigits(1...12))) + "초" } ?? "무제한"
        let memory = memoryLimitMB.map { "\($0) MB" } ?? "무제한"
        return "시간 " + time + "  ·  메모리 " + memory
    }

    var valid: Bool {
        (timeLimitSeconds.map { $0.isFinite && $0 > 0 } ?? true) &&
        (memoryLimitMB.map { $0 > 0 && $0 <= Int.max / 1_048_576 } ?? true) &&
        !title.trimmed.isEmpty && !examples.isEmpty &&
        examples.allSatisfy { !$0.expected.trimmed.isEmpty }
    }

    mutating func finish(passed: Bool, now: Date = Date()) {
        guard !solved else { return }
        if passed {
            attempt.completed = now
            history.insert(attempt, at: 0)
        } else {
            attempt.wrong += 1
        }
    }

    mutating func retry(keepCode: Bool = false) {
        let previous = attempt
        attempt = Attempt(language: keepCode ? previous.language : nil)
        if keepCode { attempt.drafts = previous.drafts }
    }

    mutating func revise(_ edit: Problem) {
        if solved && (examples != edit.examples || timeLimitSeconds != edit.timeLimitSeconds ||
                      memoryLimitMB != edit.memoryLimitMB) {
            retry(keepCode: true)
        }
        inputDescription = edit.inputDescription
        constraints = edit.constraints
        outputDescription = edit.outputDescription
        timeLimitSeconds = edit.timeLimitSeconds
        memoryLimitMB = edit.memoryLimitMB
        title = edit.title.trimmed
        statement = edit.statement
        examples = edit.examples
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func duration(_ time: TimeInterval) -> String {
    let seconds = max(0, Int(time))
    return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
}

struct PracticeClock {
    private var start: TimeInterval?
    var running: Bool { start != nil }
    mutating func resume(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if start == nil { start = now }
    }
    func delta(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        guard let start else { return 0 }
        return max(0, now - start)
    }
    mutating func pause(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval {
        defer { start = nil }
        return delta(at: now)
    }
}
