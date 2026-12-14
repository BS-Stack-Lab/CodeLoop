import SwiftUI

@MainActor
final class Session: ObservableObject {
    @Published private(set) var problems: [Problem] = []
    @Published private(set) var index: Int?
    @Published private(set) var report: Report?
    @Published private(set) var clock = PracticeClock()
    @Published private(set) var job: Task<Report, Never>?
    @Published private(set) var message: String?
    @Published private(set) var readOnly = true
    @Published private(set) var loading = false
    @Published private(set) var pending = false
    private let library: Library
    private var saveTask: Task<Void, Never>?
    private var stopped = false

    var current: Problem? { index.map { problems[$0] } }
    var problemFolder: URL { library.folder }
    var currentFolder: URL? { current.flatMap { library.directory(for: $0.id) } }
    var skippedFolders: [String] { library.unreadable }
    var busy: Bool { job != nil }

    init(library: Library = .local) {
        self.library = library
    }

    func reload() {
        Task { await loadLibrary() }
    }

    func loadLibrary() async {
        guard index == nil, !pending, !loading else { return }
        loading = true
        readOnly = true
        message = nil
        defer { loading = false }
        do {
            // Keep the main window responsive while macOS waits for folder access.
            problems = try await Task.detached(priority: .userInitiated) { [library] in
                try library.read()
            }.value
            readOnly = false
            message = nil
        }
        catch {
            readOnly = true
            message = "문제 파일을 열 수 없습니다. 원본을 보존했습니다. \(error.localizedDescription)"
        }
    }

    func save() {
        saveTask?.cancel()
        guard !readOnly, var snapshot = current else { return }
        do {
            snapshot.attempt.seconds += clock.delta()
            try library.write(snapshot)
            message = nil
            pending = false
        } catch {
            pending = true
            message = "저장 실패 · \(error.localizedDescription)"
        }
    }

    func open(_ id: UUID) {
        stopped = false
        guard !readOnly, !busy, let i = problems.firstIndex(where: { $0.id == id }) else { return }
        pause()
        index = i
        report = nil
        if !problems[i].solved && problems[i].attempt.language != nil { clock.resume() }
    }

    func pause() {
        if let index, clock.running {
            let elapsed = clock.pause()
            problems[index].attempt.seconds += elapsed
        }
    }

    func stop() {
        stopped = true
        job?.cancel()
        pause()
        if index != nil || pending { save() }
    }

    func close() {
        guard !busy else { return }
        stop()
        guard !pending else { return }
        index = nil
        report = nil
    }

    func toggle() {
        stopped = false
        guard !busy, current?.solved == false, current?.attempt.language != nil else { return }
        if clock.running { pause(); save() } else { clock.resume() }
    }

    func submitForm(_ edit: Problem) {
        guard !readOnly, !busy, edit.valid else { return }
        if let index {
            problems[index].revise(edit)
            report = nil
        } else {
            var new = edit
            new.title = edit.title.trimmed
            problems.insert(new, at: 0)
            open(new.id)
        }
        if current?.solved == false && current?.attempt.language != nil { clock.resume() }
        save()
    }

    func retry() {
        guard let index, !busy, problems[index].solved else { return }
        problems[index].retry()
        report = nil
        save()
    }

    func choose(_ language: Language) {
        guard let index, !busy, !problems[index].solved else { return }
        if problems[index].attempt.language == nil { clock.resume() }
        problems[index].attempt.language = language
        report = nil
        save()
    }

    func type(_ text: String) {
        guard let index, !busy, clock.running, problems[index].attempt.code != text else { return }
        problems[index].attempt.code = text
        report = nil
        pending = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.save() }
        }
    }

    func grade() {

        stopped = false
        guard let index, !busy, clock.running else { return }
        let problem = problems[index]
        guard !problem.attempt.code.trimmed.isEmpty else { return }
        pause()
        save()
        report = nil
        let work = Task.detached(priority: .userInitiated) { Judge().grade(problem) }
        job = work
        Task {
            let result = await work.value
            job = nil
            report = work.isCancelled ? .cancelled : result
            if let passed = report?.passed { problems[index].finish(passed: passed) }
            if !stopped && !problems[index].solved { clock.resume() }
            save()
        }
    }
}
