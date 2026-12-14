import SwiftUI

@main
struct SessionChecks {
    @MainActor
    static func main() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = Library(folder: tmp.appendingPathComponent("CodeLoop/Problems"))
        let s = Session(library: store)
        await s.loadLibrary()
        let problem = Problem(title: "A + B", statement: "두 정수의 합을 출력하세요.",
            examples: [Example(input: "3 5", expected: "8"), Example(input: "10 20", expected: "30")])
        s.submitForm(problem)
        let registered = try store.read()
        precondition(registered.first?.id == problem.id && s.currentFolder != nil)
        precondition(s.current!.attempt.language == nil && !s.clock.running)
        s.choose(.python)
        precondition(s.clock.running)
        s.type("print(0)")
        s.grade()
        while s.busy { try await Task.sleep(for: .milliseconds(20)) }
        precondition(s.current!.attempt.wrong == 1 && s.clock.running)
        s.choose(.java)
        s.type("class Main {}")
        s.choose(.python)
        precondition(s.current!.attempt.code == "print(0)")
        s.toggle()
        precondition(!s.clock.running)
        s.close()
        let next = Session(library: Library(folder: store.folder))
        await next.loadLibrary()
        next.open(problem.id)
        precondition(next.current!.attempt.wrong == 1)
        next.type("print(sum(map(int, input().split())))")
        next.grade()
        while next.busy { try await Task.sleep(for: .milliseconds(20)) }
        precondition(next.current!.solved && !next.clock.running)
        let saved = try store.read()[0]
        precondition(saved.history.count == 1 && saved.history[0].wrong == 1)
        var edit = saved
        edit.examples.append(Example(input: "0 0", expected: "0"))
        next.submitForm(edit)
        precondition(next.current!.attempt.code == saved.attempt.code && !next.current!.solved)
        next.grade()
        while next.busy { try await Task.sleep(for: .milliseconds(20)) }
        next.retry()
        precondition(next.current!.history.count == 2 && next.current!.attempt.code.isEmpty)
        next.close()
        let latest = Session(library: Library(folder: store.folder))
        await latest.loadLibrary()
        latest.open(problem.id)
        precondition(latest.current!.history.count == 2 && latest.current!.attempt.code.isEmpty)
        precondition(latest.current!.history[1].drafts["Java"] == "class Main {}")
        precondition(latest.current!.history[1].wrong == 1 && latest.current!.history[0].wrong == 0)
        latest.close()
        print("PASS register, switch drafts, pause, resume, judge, add case, complete and retry")
    }
}
