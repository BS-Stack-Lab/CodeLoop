import Foundation

@main
struct StorageChecks {
    static func main() throws {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        let root = tmp.appendingPathComponent("Problems")
        let store = Library(folder: root)
        let empty = try store.read()
        precondition(empty.isEmpty && fm.fileExists(atPath: root.path))
        var item = Problem(title: "../합: 문제", statement: "두 수", examples: [Example(input: "3 4", expected: "7")])
        let other = Problem(title: item.title, examples: [Example(expected: "0")])
        item.attempt.language = .python
        item.attempt.drafts = ["Java": "class Main {}", "JavaScript": "console.log(7)", "C": "int main(){}"]
        item.attempt.code = "print(7)"
        item.attempt.seconds = 36
        item.finish(passed: false)
        item.finish(passed: true)
        let solved = item
        try store.write(item)
        try store.write(other)
        let dir = store.directory(for: item.id)!
        let second = store.directory(for: other.id)!
        precondition(dir != second && dir.deletingLastPathComponent().path == root.path)
        precondition(!fm.fileExists(atPath: root.appendingPathComponent("problems.json").path))
        for path in ["problem.json", "testcases.json", "history.json"] {
            let content = try String(contentsOf: dir.appendingPathComponent(path), encoding: .utf8)
            precondition(!content.contains("print(7)") && !content.contains("drafts"))
        }
        for lang in Language.allCases {
            let url = dir.appendingPathComponent("solutions/1/" + lang.file)
            let text = try String(contentsOf: url, encoding: .utf8)
            precondition(text == item.attempt.drafts[lang.rawValue])
        }
        let secondFile = second.appendingPathComponent("history.json")
        let untouched = try Data(contentsOf: secondFile)
        item.retry()
        item.attempt.language = .python
        item.title = "제목 변경"
        item.attempt.code = "print(3+4)"
        try store.write(item)
        precondition(store.directory(for: item.id) == dir)
        let check = try Data(contentsOf: secondFile)
        precondition(untouched == check)
        let reloaded = try Library(folder: root).read()
        precondition(reloaded.map(\.id) == [other.id, item.id])
        precondition(reloaded[1].attempt.code == "print(3+4)" && reloaded[1].history.first?.code == "print(7)")
        let secondRound = try String(contentsOf: dir.appendingPathComponent("solutions/2/main.py"), encoding: .utf8)
        precondition(secondRound == item.attempt.code)
        print("PASS separate folders, same title, path handling, source types, history and retry")

        let broken = Data("invalid".utf8)
        try broken.write(to: secondFile)
        let good = try store.read()
        precondition(good.count == 1 && good.first?.id == item.id && store.unreadable.count == 1)
        try store.write(item)
        let after = try Data(contentsOf: secondFile)
        precondition(after == broken)
        print("PASS corrupt problem isolation")

        for older in [false, true] {
            let legacyRoot = tmp.appendingPathComponent(older ? "v10" : "v11")
            try fm.createDirectory(at: legacyRoot, withIntermediateDirectories: true)
            let old = tmp.appendingPathComponent("old.json")
            let file = older ? old : legacyRoot.appendingPathComponent("problems.json")
            let data = try JSONEncoder().encode([item, other])
            try data.write(to: file)
            let migrated = Library(folder: legacyRoot, legacyFile: old)
            let imported = try migrated.read()
            precondition(imported.map(\.id) == [item.id, other.id])
            let next = try Library(folder: legacyRoot, legacyFile: old).read()
            let original = try Data(contentsOf: file)
            precondition(original == data && next.count == 2 && next[0].history.count == 1)
            precondition(next[0].history[0].drafts == solved.attempt.drafts)
            precondition(next[0].history[0].wrong == 1 && next[0].history[0].seconds == 36)
        }
        let badLegacy = tmp.appendingPathComponent("invalid.json")
        try broken.write(to: badLegacy)
        let bad = Library(folder: tmp.appendingPathComponent("corrupt"), legacyFile: badLegacy)
        do { _ = try bad.read(); fatalError("invalid legacy library ignored") }
        catch is DecodingError {}
        let original = try Data(contentsOf: badLegacy)
        precondition(original == broken)
        print("PASS both migration paths, preservation, deduplication and corrupt legacy handling")
    }
}
