import Foundation

@main
struct Checks {
    static func main() async throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        let store = Library(folder: tmp)
        let empty = try store.read()
        precondition(empty.isEmpty)
        var p = Problem(title: "두 수 더하기", statement: "한 줄에 합을 출력합니다.",
                        examples: [Example(input: "3 5", expected: "8"), Example(input: "-2 0", expected: "-2")])
        p.attempt.language = .python
        var clock = PracticeClock()
        clock.resume(at: 10)
        clock.resume(at: 11)
        p.attempt.seconds += clock.pause(at: 25)
        precondition(clock.delta(at: 100) == 0)
        clock.resume(at: 100)
        p.attempt.seconds += clock.pause(at: 145)
        precondition(duration(p.attempt.seconds) == "00:01:00")
        p.finish(passed: false)
        p.attempt.code = "저장 테스트"
        p.finish(passed: true)
        p.finish(passed: true)
        p.retry()
        try store.write(p)
        p = try store.read()[0]
        precondition(p.attempt.code.isEmpty && p.attempt.wrong == 0 && p.history.count == 1)
        precondition(p.history[0].wrong == 1 && p.history[0].seconds == 60 && p.history[0].code == "저장 테스트")
        precondition(Judge.normalize("  a \r\nb\t\n") == "  a\nb")
        print("PASS storage, history, retry, timing, normalization")
        let programs: [Language: String] = [
            .python: "print(sum(map(int,input().split())))",
            .java: "import java.util.Scanner; public class Main { public static void main(String[] args) { Scanner s = new Scanner(System.in); System.out.println(s.nextInt()+s.nextInt()); } }",
            .javascript: #"const [a,b]=require("fs").readFileSync(0,"utf8").trim().split(/\s+/).map(Number); console.log(a+b)"#,
            .c: "#include <stdio.h>\nint main(void){int a,b;scanf(\"%d%d\",&a,&b);printf(\"%d\\n\",a+b);}"
        ]
        for language in Language.allCases {
            p.attempt.language = language
            p.attempt.code = programs[language]!
            p.timeLimitSeconds = 5
            p.memoryLimitMB = 512
            let good = Judge().grade(p)
            guard good.passed == true else { fatalError("\(language) \(good)") }
            var tight = p
            tight.memoryLimitMB = 1
            guard case .checked(let limited) = Judge().grade(tight),
                  limited.count == 2, limited.allSatisfy({ $0.message == "메모리 초과" && !$0.passed })
            else { fatalError("memory check failed for \(language)") }
            var wrong = p
            wrong.examples[0].expected = "9"
            wrong.examples[1].expected = "2"
            let bad = Judge().grade(wrong)
            guard case .checked(let rows) = bad, rows.count == 2, rows.allSatisfy({ !$0.passed }) else {
                fatalError("\(language) wrong output \(bad)")
            }
            wrong.finish(passed: bad.passed!)
            precondition(wrong.attempt.wrong == 1)
            print("PASS \(language.rawValue) correct + incorrect + 1 MB memory limit")
        }
        p.attempt.code = "bad syntax"
        guard case .compilation = Judge().grade(p) else { fatalError("compile error") }
        p.attempt.language = .python
        p.examples = [Example(expected: "ok")]
        p.timeLimitSeconds = 0.8
        for (code, reason) in [("while True: pass", "시간 초과"), ("print('x'*300000)", "출력 제한 초과"),
                               ("raise ValueError()", "실행 오류")] {
            p.attempt.code = code
            guard case .checked(let rows) = Judge().grade(p), rows.first?.message == reason
            else { fatalError(reason) }
        }
        p.attempt.code = "while True: pass"
        p.timeLimitSeconds = nil
        let infinite = p
        let task = Task.detached { Judge().grade(infinite) }
        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()
        guard case .cancelled = await task.value else { fatalError("cancel") }
        print("PASS compiler, timeout, output limit, runtime error, cancellation")
    }
}
