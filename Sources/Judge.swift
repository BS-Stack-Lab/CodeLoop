import Darwin
import Foundation

struct Verdict: Identifiable {
    let id: UUID
    let passed: Bool
    let message: String
    let output: String
    let elapsed: Double
    let peakBytes: UInt64
}

enum Report {
    case checked([Verdict])
    case compilation(String)
    case unavailable(String)
    case cancelled
    var passed: Bool? {
        switch self {
        case .checked(let rows): return !rows.isEmpty && rows.allSatisfy(\.passed)
        case .compilation: return false
        case .unavailable, .cancelled: return nil
        }
    }
}

private struct Failure: LocalizedError {
    var errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

private struct Output {
    var stdout = Data()
    var stderr = Data()
    var failure: String?
    var elapsed: Double = 0
    var peakBytes: UInt64 = 0
    var text: String { String(decoding: stdout, as: UTF8.self) }
    var diagnostic: String { String(decoding: stderr.prefix(8192), as: UTF8.self) }
}

private struct Toolchain {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    var paths: [String] {
        let versions = home + "/.nvm/versions/node"
        let nodes = (try? FileManager.default.contentsOfDirectory(atPath: versions)) ?? []
        let nodePaths = nodes.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { versions + "/" + $0 + "/bin" }
        return ["/opt/homebrew/bin", "/usr/local/bin"] + nodePaths +
            [home + "/.volta/bin", home + "/.local/bin", "/usr/bin", "/bin"]
    }
    func binary(_ name: String) throws -> String {
        for folder in paths {
            let file = folder + "/" + name
            if FileManager.default.isExecutableFile(atPath: file) { return file }
        }
        throw Failure("\(name) 실행 파일을 찾을 수 없습니다. 설치 상태를 확인하세요.")
    }
    func commands(_ language: Language) throws -> ([String]?, [String]) {
        switch language {
        case .python: return (nil, [try binary("python3"), "-I", "main.py"])
        case .javascript: return (nil, [try binary("node"), "main.js"])
        case .java:
            return ([try binary("javac"), "-proc:none", "-encoding", "UTF-8", "Main.java"],
                    [try binary("java"), "-cp", ".", "Main"])
        case .c:
            return ([try binary("clang"), "-std=c17", "-O2", "main.c", "-o", "main"], ["./main"])
        }
    }
}

// One process group per execution. Drain both pipes while the child runs so
// verbose solutions cannot stall the app or grow an unbounded output file.
private struct Execution {
    let directory: URL
    let environment: [String]
    let limit = 256 * 1024

    // Sample the running process group. wait4 also reports the main process's
    // peak RSS on exit, including brief allocations between samples.
    private func residentBytes(group: pid_t) -> UInt64 {
        var members = [pid_t](repeating: 0, count: 32)
        var count: Int32
        repeat {
            let bytes = Int32(members.count * MemoryLayout<pid_t>.stride)
            count = proc_listpids(UInt32(PROC_PGRP_ONLY), UInt32(group), &members, bytes)
            if count < bytes { break }
            members = [pid_t](repeating: 0, count: members.count * 2)
        } while true
        let pids = count > 0 ? members.prefix(Int(count) / MemoryLayout<pid_t>.stride) : [group][...]
        var total: UInt64 = 0
        for pid in pids where pid > 0 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            if proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size {
                total += info.pti_resident_size
            }
        }
        return total
    }

    func run(_ command: [String], input: String, timeout: Double?, memoryMB: Int? = nil) throws -> Output {
        let stdinURL = directory.appendingPathComponent("input")
        try Data(input.utf8).write(to: stdinURL, options: .atomic)
        let stdin = try FileHandle(forReadingFrom: stdinURL)
        defer { try? stdin.close() }
        let out = Pipe(), err = Pipe()
        let readers = [out.fileHandleForReading, err.fileHandleForReading]
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        func check(_ code: Int32) throws {
            if code != 0 { throw Failure("\(command[0]) 실행 준비 실패 · \(String(cString: strerror(code)))") }
        }
        try check(posix_spawn_file_actions_init(&actions))
        defer { posix_spawn_file_actions_destroy(&actions) }
        try check(posix_spawnattr_init(&attributes))
        defer { posix_spawnattr_destroy(&attributes) }
        try check(posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)))
        try check(posix_spawnattr_setpgroup(&attributes, 0))
        if #available(macOS 26, *) {
            try check(posix_spawn_file_actions_addchdir(&actions, directory.path))
        } else {
            try check(posix_spawn_file_actions_addchdir_np(&actions, directory.path))
        }
        for (index, file) in [stdin, out.fileHandleForWriting, err.fileHandleForWriting].enumerated() {
            try check(posix_spawn_file_actions_adddup2(&actions, file.fileDescriptor, Int32(index)))
        }
        for file in readers {
            guard fcntl(file.fileDescriptor, F_SETFL, O_NONBLOCK) != -1 else {
                throw Failure("출력 스트림 준비에 실패했습니다.")
            }
        }
        var argv = command.map { strdup($0) } + [nil]
        var env = environment.map { strdup($0) } + [nil]
        defer { (argv + env).forEach { free($0) } }
        var pid: pid_t = 0
        let executable = command[0] == "./main" ? directory.appendingPathComponent("main").path : command[0]
        let started = ProcessInfo.processInfo.systemUptime
        try check(posix_spawn(&pid, executable, &actions, &attributes, &argv, &env))
        try? out.fileHandleForWriting.close()
        try? err.fileHandleForWriting.close()
        let memoryBytes = memoryMB.map { UInt64($0) * 1_048_576 }
        var result = Output()
        var buffer = [UInt8](repeating: 0, count: 16384)
        var status: Int32 = 0
        var reaped = false
        defer {
            kill(-pid, SIGKILL)
            if !reaped {
                while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
            }
        }
        while true {
            var drained = false
            for (index, file) in readers.enumerated() {
                let count = Darwin.read(file.fileDescriptor, &buffer, buffer.count)
                if count > 0 {
                    drained = true
                    if result.stdout.count + result.stderr.count + count > limit {
                        result.failure = "출력 제한 초과"
                        return result
                    }
                    if index == 0 { result.stdout.append(contentsOf: buffer.prefix(count)) }
                    else { result.stderr.append(contentsOf: buffer.prefix(count)) }
                }
            }
            if Task.isCancelled { throw CancellationError() }
            if reaped {
                if !drained { break }
                continue
            }
            var usage = rusage()
            let state = wait4(pid, &status, WNOHANG, &usage)
            result.elapsed = ProcessInfo.processInfo.systemUptime - started
            if state == pid {
                reaped = true
                result.peakBytes = max(result.peakBytes, UInt64(max(0, usage.ru_maxrss)))
            } else if state == -1 && errno != EINTR {
                throw Failure("실행 상태를 확인할 수 없습니다.")
            } else if memoryBytes != nil {
                result.peakBytes = max(result.peakBytes, residentBytes(group: pid))
            }
            if let maximum = memoryBytes, result.peakBytes > maximum {
                result.failure = "메모리 초과"
                return result
            }
            if let timeout, result.elapsed > timeout {
                result.failure = "시간 초과"
                return result
            }
            if !drained && !reaped { usleep(1000) }
        }
        if memoryBytes != nil && result.peakBytes == 0 && status == 0 {
            throw Failure("실행 메모리를 측정할 수 없습니다.")
        }
        if status != 0 { result.failure = "실행 오류" }
        return result
    }
}

struct Judge {
    static func normalize(_ text: String) -> String {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n").map { line in
                var value = line
                while value.last == " " || value.last == "\t" { value.removeLast() }
                return value
            }
        while lines.last == "" { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    func grade(_ problem: Problem) -> Report {
        guard problem.valid, !problem.attempt.code.trimmed.isEmpty else {
            return .unavailable("문제와 코드, 예상 출력을 확인하세요.")
        }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("CodeLoop-" + UUID().uuidString)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: false,
                                   attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: folder) }
            let tools = Toolchain()
            guard let language = problem.attempt.language else { return .unavailable("풀이 언어를 선택하세요.") }
            let (compile, execute) = try tools.commands(language)
            try problem.attempt.code.write(to: folder.appendingPathComponent(language.file),
                                           atomically: true, encoding: .utf8)
            let process = Execution(directory: folder, environment: [
                "PATH=" + tools.paths.joined(separator: ":"), "HOME=" + folder.path,
                "TMPDIR=" + folder.path, "LANG=en_US.UTF-8", "LC_ALL=en_US.UTF-8"
            ])
            try Task.checkCancellation()
            if let compile {
                let build = try process.run(compile, input: "", timeout: 20)
                if let error = build.failure {
                    if build.diagnostic.contains("Unable to locate a Java Runtime") ||
                        build.diagnostic.contains("xcode-select:") {
                        return .unavailable(build.diagnostic)
                    }
                    return .compilation(build.diagnostic.isEmpty ? error : build.diagnostic)
                }
            }
            var rows = [Verdict]()
            for example in problem.examples {
                try Task.checkCancellation()
                var input = example.input
                if !input.isEmpty && !input.hasSuffix("\n") { input += "\n" }
                let output = try process.run(execute, input: input, timeout: problem.timeLimitSeconds,
                                             memoryMB: problem.memoryLimitMB)
                let ok = output.failure == nil && Self.normalize(output.text) == Self.normalize(example.expected)
                let actual = output.failure != nil && !output.diagnostic.isEmpty ? output.diagnostic : output.text
                rows.append(Verdict(id: example.id, passed: ok,
                                    message: output.failure ?? (ok ? "통과" : "출력 불일치"),
                                    output: String(actual.prefix(4096)),
                                    elapsed: output.elapsed, peakBytes: output.peakBytes))
            }
            return .checked(rows)
        } catch is CancellationError { return .cancelled }
        catch { return .unavailable(error.localizedDescription) }
    }
}
