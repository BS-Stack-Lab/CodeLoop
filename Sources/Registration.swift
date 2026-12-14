import SwiftUI

struct Registration: View {
    @State private var draft: Problem
    @State private var timeText: String
    @State private var memoryText: String
    let editing: Bool
    let cancel: () -> Void
    let submit: (Problem) -> Void

    init(draft: Problem, editing: Bool, cancel: @escaping () -> Void, submit: @escaping (Problem) -> Void) {
        _draft = State(initialValue: draft)
        _timeText = State(initialValue: draft.timeLimitSeconds.map { String($0) } ?? "")
        _memoryText = State(initialValue: draft.memoryLimitMB.map { String($0) } ?? "")
        self.editing = editing
        self.cancel = cancel
        self.submit = submit
    }

    private var parsed: Problem {
        var item = draft
        item.timeLimitSeconds = timeText.trimmed.isEmpty ? nil : (Double(timeText.trimmed) ?? 0)
        item.memoryLimitMB = memoryText.trimmed.isEmpty ? nil : (Int(memoryText.trimmed) ?? 0)
        return item
    }

    private var limitError: String? {
        if let value = parsed.timeLimitSeconds, !value.isFinite || value <= 0 {
            return "시간은 0보다 큰 초 단위 숫자를 입력하세요."
        }
        if let value = parsed.memoryLimitMB, value <= 0 || value > Int.max / 1_048_576 {
            return "메모리는 0보다 큰 정수(MB)를 입력하세요."
        }
        return nil
    }

    private func optional(_ path: WritableKeyPath<Problem, String?>) -> Binding<String> {
        Binding(get: { draft[keyPath: path] ?? "" },
                set: { draft[keyPath: path] = $0.isEmpty ? nil : $0 })
    }

    private func line(_ label: String, _ value: Binding<String>, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).foregroundStyle(Color.quiet).fontWeight(.medium)
            TextField(label, text: value, prompt: Text(hint).foregroundColor(Color.quiet.opacity(0.58)))
                .textFieldStyle(.plain).padding(.horizontal, 11).frame(height: 35)
                .background(Color.base, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.rule))
                .accessibilityLabel(label)
        }
    }

    private func field(_ label: String, _ text: Binding<String>, _ example: String,
                       height: CGFloat = 66, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).foregroundStyle(Color.quiet).fontWeight(.medium)
            ZStack(alignment: .topLeading) {
                TextEditor(text: text)
                    .scrollContentBackground(.hidden).padding(7)
                    .accessibilityLabel(label)
                if text.wrappedValue.isEmpty {
                    Text(example).foregroundStyle(Color.quiet.opacity(0.58))
                        .padding(.horizontal, 12).padding(.top, 8)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }.font(.system(size: 14, design: mono ? .monospaced : .default))
                .frame(height: height).background(Color.base, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.rule))
        }
    }

    private var descriptionFields: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                line("문제 제목", $draft.title, "예) 두 수의 합")
                field("문제 설명", $draft.statement, "두 정수 A와 B를 더하는 프로그램을 작성하세요.", height: 95)
                field("입력", optional(\.inputDescription), "첫째 줄에 두 정수 A와 B가 공백으로 구분되어 주어진다.")
                field("제한 조건", optional(\.constraints), "0 < A, B < 10", height: 54)
                field("출력", optional(\.outputDescription), "첫째 줄에 A와 B의 합을 출력한다.")
            }.padding(.trailing, 10).padding(.bottom, 4)
        }
    }

    private var limits: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("제한").font(.headline)
                Spacer()
                Text("케이스별 적용 · 빈칸은 무제한").font(.callout).foregroundStyle(Color.quiet)
            }
            HStack(spacing: 12) {
                line("시간 제한 (초)", $timeText, "예) 1.5")
                line("메모리 제한 (MB)", $memoryText, "예) 256")
            }
            if let limitError { Text(limitError).foregroundStyle(Color.fail).font(.callout) }
        }
    }

    private var cases: some View {
        VStack(spacing: 12) {
            HStack {
                Text("테스트 케이스").font(.headline)
                Text("\(draft.examples.count)").foregroundStyle(Color.lightBlue)
                Spacer()
                Button { draft.examples.append(Example()) } label: {
                    Label("케이스 추가", systemImage: "plus")
                }.buttonStyle(.plain).foregroundStyle(Color.lightBlue)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach($draft.examples) { $example in
                            VStack(spacing: 10) {
                                HStack {
                                    let i = draft.examples.firstIndex(where: { $0.id == example.id }) ?? 0
                                    Text("Case \(i+1)").font(.system(.subheadline, design: .monospaced).bold())
                                    Spacer()
                                    Button {
                                        let id = example.id
                                        draft.examples.removeAll { $0.id == id }
                                    } label: { Image(systemName: "trash") }
                                    .buttonStyle(.plain).disabled(draft.examples.count == 1).help("케이스 삭제")
                                }
                                HStack(spacing: 10) {
                                    field("표준 입력", $example.input, "1 2", height: 86, mono: true)
                                    field("예상 출력 (필수)", $example.expected, "3", height: 86, mono: true)
                                }
                            }.padding(14).background(Color.raised, in: RoundedRectangle(cornerRadius: 10))
                                .id(example.id)
                        }
                    }
                }.onAppear {
                    if editing, let last = draft.examples.last, last.expected.isEmpty {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }.onChange(of: draft.examples.count) { before, after in
                    if after > before, let last = draft.examples.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(editing ? "문제 및 케이스 편집" : "새 문제 등록").font(.title2.bold())
                Spacer()
                if !editing { Text("풀이 언어는 문제를 열고 선택하세요.").foregroundStyle(Color.quiet) }
            }.padding(.horizontal, 22).frame(height: 56)
            Rule()
            HStack(alignment: .top, spacing: 18) {
                descriptionFields.frame(width: 402)
                Color.rule.frame(width: 1)
                VStack(spacing: 16) { limits; Rule(); cases }
            }.padding(20)
            Rule()
            HStack {
                Text(draft.solved ? "케이스나 실행 제한을 바꾸면 기존 기록을 보관하고 새 풀이를 시작합니다." :
                        "제목과 각 케이스의 예상 출력을 입력해 주세요.")
                    .font(.callout).foregroundStyle(Color.quiet)
                Spacer()
                Button("취소", action: cancel).buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button(editing ? "변경 저장" : "등록하고 풀기") { submit(parsed) }
                    .buttonStyle(ActionStyle(primary: true)).disabled(!parsed.valid)
            }.padding(.horizontal, 20).frame(height: 64)
        }.frame(width: 876, height: min(674, max(500, (NSScreen.main?.visibleFrame.height ?? 780) - 120)))
            .background(Color.panel).preferredColorScheme(.dark)
    }
}
