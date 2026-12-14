import SwiftUI

struct Workspace: View {
    @ObservedObject var session: Session
    let problem: Problem
    let edit: (Bool) -> Void
    @State private var history = false
    @State private var folderError = false
    private var attempt: Attempt { problem.attempt }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Button(action: session.close) {
                    Label("내 문제", systemImage: "chevron.left")
                }.buttonStyle(.plain).foregroundStyle(Color.lightBlue).disabled(session.busy)
                Divider().frame(height: 18)
                Text(problem.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                if let directory = session.currentFolder {
                    Button {
                        folderError = !NSWorkspace.shared.open(directory)
                    } label: { Image(systemName: "folder") }
                        .buttonStyle(.plain).foregroundStyle(Color.lightBlue)
                        .accessibilityLabel("이 문제의 폴더 열기").help("이 문제의 폴더 열기")
                        .alert("문제 폴더를 열 수 없습니다", isPresented: $folderError) {
                            Button("확인", role: .cancel) {}
                        } message: { Text(directory.path) }
                }
                Spacer()
                if problem.solved {
                    Label("풀이 완료", systemImage: "checkmark.circle.fill").foregroundStyle(Color.pass)
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Stat(seconds: attempt.seconds + session.clock.delta(), wrong: attempt.wrong)
                }
                if !problem.solved && attempt.language != nil {
                    Button(action: session.toggle) {
                        Image(systemName: session.clock.running ? "pause.fill" : "play.fill")
                            .frame(width: 28, height: 28).background(Color.raised, in: Circle())
                    }.buttonStyle(.plain).disabled(session.busy)
                        .help(session.clock.running ? "풀이 일시정지" : "풀이 계속")
                }
            }.padding(.horizontal, 21).frame(height: 58).background(Color.panel)
            Rule()
            PaneSplit(horizontal: true) {
                VStack(spacing: 0) {
                    HStack(spacing: 22) {
                        tab("문제 설명", selected: !history) { history = false }
                        tab("풀이 기록 \(problem.history.count)", selected: history) { history = true }
                        Spacer()
                        Button { edit(false) } label: { Image(systemName: "square.and.pencil") }
                            .buttonStyle(.plain).disabled(session.busy).help("문제 편집")
                    }.padding(.horizontal, 20).frame(height: 46)
                    Rule()
                    ScrollView {
                        if history {
                            HistoryView(problem: problem)
                        } else {
                            ProblemView(problem: problem)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }.frame(minWidth: 310, idealWidth: 405, maxWidth: .infinity)
                    .background(Color.panel)
            } second: {
                PaneSplit(horizontal: false) {
                    editor.frame(minHeight: 215, idealHeight: 430, maxHeight: .infinity)
                } second: {
                    Results(view: session.report, problem: problem, busy: session.busy)
                        .frame(minHeight: 140, idealHeight: 200, maxHeight: .infinity)
                }.frame(minWidth: 520, maxWidth: .infinity)
            }
            Rule()
            HStack(spacing: 16) {
                Button { edit(true) } label: { Label("테스트 케이스 추가", systemImage: "plus") }
                    .buttonStyle(ActionStyle()).disabled(session.busy)
                Spacer()
                if problem.solved {
                    Text("이전 풀이와 기록은 그대로 보관됩니다.").foregroundStyle(Color.quiet)
                    Button(action: session.retry) { Label("다시 풀기", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(ActionStyle(primary: true))
                } else if session.busy {
                    Button("채점 중단") { session.job?.cancel() }.buttonStyle(ActionStyle())
                } else {
                    Text("⌘ ↩").foregroundStyle(Color.quiet)
                    Button(action: session.grade) { Label("채점하기", systemImage: "play.fill") }
                        .buttonStyle(ActionStyle(primary: true)).keyboardShortcut(.return, modifiers: .command)
                        .disabled(!session.clock.running || attempt.code.trimmed.isEmpty)
                }
            }.padding(.horizontal, 20).frame(height: 64).background(Color.panel)
        }
    }

    private func tab(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).fontWeight(.semibold).foregroundStyle(selected ? Color.lightBlue : Color.quiet)
                .frame(height: 46)
                .overlay(alignment: .bottom) { if selected { Color.lightBlue.frame(height: 2) } }
        }.buttonStyle(.plain)
    }

    private var editor: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundStyle(Color.lightBlue)
                Text(attempt.language?.file ?? "풀이 코드").font(.system(size: 13, design: .monospaced))
                Spacer()
                if session.message == nil {
                    Text(session.pending ? "저장 중" : "저장됨").foregroundStyle(Color.quiet).font(.caption)
                }
                if let selected = attempt.language {
                    Picker("풀이 언어", selection: Binding(get: { selected }, set: session.choose)) {
                        ForEach(Language.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().frame(width: 124).disabled(problem.solved || session.busy)
                }
            }.padding(.horizontal, 16).frame(height: 46).background(Color.panel)
            Rule()
            if let language = attempt.language {
                ZStack {
                    SourceEditor(text: attempt.code, editable: session.clock.running, changed: session.type)
                        .id(attempt.id.uuidString + language.rawValue)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if !session.clock.running && !session.busy && !problem.solved {
                        Color.base.opacity(0.97)
                        Button(action: session.toggle) { Label("풀이 계속하기", systemImage: "play.fill") }
                            .buttonStyle(ActionStyle(primary: true))
                    }
                }
            } else {
                VStack(spacing: 14) {
                    Text("풀이 언어 선택").font(.title3.bold())
                    Text("언어를 선택하면 풀이 시간이 시작됩니다.").foregroundStyle(Color.quiet)
                    HStack(spacing: 10) {
                        ForEach(Language.allCases) { language in
                            Button(language.rawValue) { session.choose(language) }.buttonStyle(ActionStyle())
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.background(Color.base)
    }
}

private struct ProblemView: View {
    let problem: Problem
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(problem.title).font(.system(size: 22, weight: .bold))
            Text(problem.limitSummary).foregroundStyle(Color.lightBlue)
            section("문제 설명", problem.statement)
            section("입력", problem.inputDescription)
            section("제한 조건", problem.constraints)
            section("출력", problem.outputDescription)
            Rule()
            Text("입출력 예시").font(.system(size: 16, weight: .semibold))
            ForEach(Array(problem.examples.enumerated()), id: \.element.id) { i, example in
                VStack(alignment: .leading, spacing: 9) {
                    Text("Case \(i+1)").font(.system(.subheadline, design: .monospaced).bold()).foregroundStyle(Color.lightBlue)
                    outputBox("입력", example.input)
                    outputBox("예상 출력", example.expected)
                }
            }
            if let language = problem.attempt.language { Text(language.hint).font(.callout).foregroundStyle(Color.quiet) }
        }.textSelection(.enabled).padding(22).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func section(_ title: String, _ content: String?) -> some View {
        if let content, !content.trimmed.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(content).font(.system(size: 15)).lineSpacing(5)
                    .foregroundStyle(Color(rgb: 0xdbe4f3)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func outputBox(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.caption).foregroundStyle(Color.quiet)
            Text(value.isEmpty ? "입력 없음" : value).font(.system(size: 14, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.base, in: RoundedRectangle(cornerRadius: 7))
    }
}

private struct HistoryView: View {
    let problem: Problem
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if problem.history.isEmpty { Text("풀이를 완료하면 기록이 여기에 표시됩니다.").foregroundStyle(Color.quiet) }
            ForEach(problem.history) { entry in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(entry.language?.rawValue ?? "언어 미선택").bold()
                        Spacer()
                        if let date = entry.completed { Text(date.formatted()).font(.caption).foregroundStyle(Color.quiet) }
                    }
                    Stat(seconds: entry.seconds, wrong: entry.wrong)
                    DisclosureGroup("제출 코드 보기") {
                        Text(entry.code).font(.system(.body, design: .monospaced))
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding(14).background(Color.raised, in: RoundedRectangle(cornerRadius: 10))
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Results: View {
    let view: Report?
    let problem: Problem
    let busy: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("채점 결과", systemImage: "terminal").fontWeight(.semibold)
                Spacer()
                if case .checked(let rows) = view {
                    let count = rows.filter(\.passed).count
                    Text("\(count) / \(rows.count) 통과").bold()
                        .foregroundStyle(count == rows.count ? Color.pass : Color.fail)
                } else if !problem.solved {
                    Text(problem.limitSummary).foregroundStyle(Color.quiet)
                }
            }.padding(.horizontal, 18).frame(height: 42).background(Color.panel)
            Rule()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if busy {
                        HStack { ProgressView().controlSize(.small); Text("등록한 케이스를 채점하고 있습니다…") }
                    } else {
                        switch view {
                        case .checked(let rows):
                            if problem.solved { success }
                            ForEach(rows.indices, id: \.self) { i in
                                let row = rows[i]
                                HStack {
                                    Image(systemName: row.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    Text("Case \(i+1)").monospaced()
                                    Text(row.message).bold()
                                    Spacer()
                                    Text(String(format: "%.3f초", row.elapsed)).monospacedDigit().foregroundStyle(Color.quiet)
                                    if row.peakBytes > 0 {
                                        Text(String(format: "%.1f MB", Double(row.peakBytes) / 1_048_576))
                                            .monospacedDigit().foregroundStyle(Color.quiet)
                                    }
                                }.foregroundStyle(row.passed ? Color.pass : Color.fail)
                                if !row.passed {
                                    Text("예상 출력\n" + String(problem.examples[i].expected.prefix(4096)) +
                                         "\n\n실행 결과\n" + (row.output.isEmpty ? "(출력 없음)" : row.output))
                                        .font(.system(.body, design: .monospaced)).padding(12)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.panel, in: RoundedRectangle(cornerRadius: 6))
                                }
                            }
                        case .compilation(let text): Text("컴파일 오류\n" + text).foregroundStyle(Color.fail).monospaced()
                        case .unavailable(let text): Text(text).foregroundStyle(Color.fail)
                        case .cancelled: Text("채점을 중단했습니다. 오답 횟수에는 포함되지 않습니다.")
                        case nil:
                            if problem.solved { success }
                            else {
                                Text("채점하면 등록한 \(problem.examples.count)개 케이스의 결과가 표시됩니다.")
                                Text("작성한 코드는 이 Mac에서 실행됩니다. 신뢰하는 코드만 실행하세요.")
                                    .font(.callout).foregroundStyle(Color.quiet)
                            }
                        }
                    }
                }.textSelection(.enabled).padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(Color.base)
    }

    private var success: some View {
        Label("정답입니다. 등록된 모든 케이스를 통과했습니다.", systemImage: "checkmark.seal.fill")
            .font(.headline).foregroundStyle(Color.pass)
    }
}
