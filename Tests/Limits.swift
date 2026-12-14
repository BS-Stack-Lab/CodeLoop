import Foundation

@main
struct Limits {
    static func main() throws {
        var p = Problem(title: "합", statement: "더하기", inputDescription: "두 정수", constraints: "0 < A, B < 10",
                        outputDescription: "합", examples: [Example(input: "3 4", expected: "7")])
        p.attempt.language = .python
        func check(_ code: String, _ expected: String) {
            p.attempt.code = code
            guard case .checked(let rows) = Judge().grade(p), let row = rows.first,
                  row.message == expected && row.passed == (expected == "통과") else {
                fatalError("Unexpected grade for " + expected)
            }
            print("PASS", row.message, String(format: "%.3fs", row.elapsed), row.peakBytes)
        }
        let slow = "import time;time.sleep(3.1);print(7)"
        let large = "block = bytearray(48*1024*1024); print(7)"
        check(slow, "통과")
        p.timeLimitSeconds = 0.15
        check(slow, "시간 초과")
        p.timeLimitSeconds = nil
        p.memoryLimitMB = 32
        check(large, "메모리 초과")
        p.memoryLimitMB = nil
        check(large, "통과")
        p.memoryLimitMB = 256
        p.timeLimitSeconds = 2.5
        check("print(7)", "통과")
        p.finish(passed: true)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = Library(folder: root)
        try store.write(p)
        let copy = try store.read()[0]
        precondition(copy.timeLimitSeconds == 2.5 && copy.memoryLimitMB == 256)
        precondition(copy.inputDescription == p.inputDescription && copy.constraints == p.constraints &&
                     copy.outputDescription == p.outputDescription && copy.examples == p.examples)
        var edited = copy
        edited.memoryLimitMB = nil
        p.revise(edited)
        precondition(!p.solved && p.history.count == 1 && p.attempt.code == "print(7)")
        p.timeLimitSeconds = 0
        precondition(!p.valid)
        p.timeLimitSeconds = nil
        p.memoryLimitMB = -1
        precondition(!p.valid)
        print("PASS storage, regrade, invalid limits")
    }
}
