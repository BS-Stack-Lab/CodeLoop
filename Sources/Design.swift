import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
    static let base = Color(rgb: 0x10151f)
    static let panel = Color(rgb: 0x181f2d)
    static let raised = Color(rgb: 0x222c3e)
    static let rule = Color(rgb: 0x303c50)
    static let quiet = Color(rgb: 0xa4b2c8)
    static let accent = Color(rgb: 0x396cf4)
    static let lightBlue = Color(rgb: 0x8db5ff)
    static let pass = Color(rgb: 0x55dfb4)
    static let fail = Color(rgb: 0xff9784)
}

struct ActionStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        Surface(config: configuration, primary: primary)
    }
    struct Surface: View {
        let config: ButtonStyleConfiguration
        let primary: Bool
        @Environment(\.isEnabled) var enabled
        @State private var hovering = false
        var body: some View {
            config.label.font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white).padding(.horizontal, 15).frame(height: 36)
                .background(primary ? Color.accent : Color.raised, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(hovering ? 0.36 : 0.08)))
                .brightness(config.isPressed ? -0.12 : hovering && enabled ? 0.06 : 0)
                .opacity(enabled ? 1 : 0.45).onHover { hovering = $0 }
        }
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(LinearGradient(colors: [.accent, Color(rgb: 0x7253dd)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 9))
            Text("CodeLoop").font(.system(size: 19, weight: .bold, design: .rounded))
        }
    }
}

struct Rule: View {
    var body: some View { Color.rule.frame(height: 1) }
}

struct Stat: View {
    let seconds: Double
    let wrong: Int
    var body: some View {
        HStack(spacing: 22) {
            Label(duration(seconds), systemImage: "stopwatch").monospacedDigit()
            Label("오답 \(wrong)회", systemImage: "xmark.circle")
                .foregroundStyle(wrong > 0 ? Color.fail : Color.quiet)
        }.font(.system(size: 14, weight: .medium)).fixedSize()
    }
}

struct LibraryView: View {
    @ObservedObject var session: Session
    @State private var search = ""
    @State private var folderError = false
    let register: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Brand()
                Spacer()
                Button {
                    folderError = !NSWorkspace.shared.open(session.problemFolder)
                } label: {
                    Label("문제 폴더 열기", systemImage: "folder")
                }
                .buttonStyle(ActionStyle())
                .help(session.problemFolder.path)
                .alert("문제 폴더를 열 수 없습니다", isPresented: $folderError) {
                    Button("확인", role: .cancel) {}
                } message: {
                    Text(session.problemFolder.path)
                }
            }.padding(.horizontal, 28).frame(height: 64).background(Color.panel)
            Rule()
            if !session.skippedFolders.isEmpty {
                HStack {
                    Label("열 수 없는 문제 폴더 \(session.skippedFolders.count)개 · 원본은 그대로 유지됩니다.",
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color.fail)
                        .help(session.skippedFolders.joined(separator: "\n"))
                    Button("다시 불러오기", action: session.reload)
                }.padding(.top, 12)
            }
            VStack(spacing: 22) {
                HStack(spacing: 14) {
                    Text("내 문제").font(.system(size: 25, weight: .bold))
                    Text("\(session.problems.count)").font(.title2.bold()).foregroundStyle(Color.lightBlue)
                    Spacer()
                    if !session.problems.isEmpty {
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundStyle(Color.quiet)
                            TextField("문제 제목 검색", text: $search).textFieldStyle(.plain)
                        }.padding(10).frame(width: 210).background(Color.raised, in: RoundedRectangle(cornerRadius: 8))
                    }
                    Button(action: register) { Label("문제 등록", systemImage: "plus") }
                        .buttonStyle(ActionStyle(primary: true)).keyboardShortcut("n")
                        .disabled(session.readOnly)
                }
                if session.problems.isEmpty {
                    VStack(spacing: 18) {
                        Spacer()
                        ZStack {
                            ForEach(0..<3) { n in
                                RoundedRectangle(cornerRadius: 13)
                                    .fill([Color.rule, Color.raised, Color(rgb: 0x274484)][n])
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.lightBlue.opacity(0.35)))
                                    .frame(width: 104, height: 76)
                                    .rotationEffect(.degrees(Double(n - 2) * 9))
                                    .offset(x: CGFloat(n - 2) * 8, y: CGFloat(n - 2) * 6)
                            }
                            Image(systemName: "terminal").font(.system(size: 36)).foregroundStyle(Color.lightBlue)
                        }.padding(.bottom, 12)
                        Text(session.readOnly ? "저장 파일을 확인해 주세요" : "첫 문제를 등록해 보세요")
                            .font(.title2.bold())
                        Text("문제와 테스트 케이스를 입력하면 이곳에서 언제든 다시 풀 수 있어요.")
                            .foregroundStyle(Color.quiet)
                        Button("새 문제 작성", action: register).buttonStyle(ActionStyle(primary: true))
                            .disabled(session.readOnly).padding(.top, 4)
                        Spacer()
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.panel, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    let matches = session.problems.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if matches.isEmpty { Text("검색 결과가 없습니다.").padding(40) }
                            ForEach(matches) { p in
                                Button { session.open(p.id) } label: {
                                    HStack(spacing: 18) {
                                        Image(systemName: p.solved ? "checkmark.circle.fill" : "circle.dashed")
                                            .font(.title2).foregroundStyle(p.solved ? Color.pass : Color.lightBlue)
                                        VStack(alignment: .leading, spacing: 7) {
                                            Text(p.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                                            Text("\(p.attempt.language?.rawValue ?? "언어 미선택")   ·   케이스 \(p.examples.count)개   ·   완료 \(p.history.count)회")
                                                .foregroundStyle(Color.quiet)
                                        }
                                        Spacer()
                                        Stat(seconds: p.attempt.seconds, wrong: p.attempt.wrong)
                                        Text(p.solved ? "풀이 보기" : "이어 풀기").foregroundStyle(Color.lightBlue)
                                        Image(systemName: "chevron.right").foregroundStyle(Color.quiet)
                                    }.padding(20).background(Color.panel, in: RoundedRectangle(cornerRadius: 12))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }.padding(.vertical, 36).padding(.horizontal, 42).frame(maxWidth: 1100)
        }
    }
}

struct PaneSplit<First: View, Second: View>: View {
    let horizontal: Bool
    let first: First
    let second: Second
    @State private var fraction: CGFloat
    @State private var initial: CGFloat?
    @State private var hovered = false

    init(horizontal: Bool, @ViewBuilder first: () -> First, @ViewBuilder second: () -> Second) {
        self.horizontal = horizontal
        self.first = first()
        self.second = second()
        _fraction = State(initialValue: horizontal ? 0.37 : 0.66)
    }
    var body: some View {
        GeometryReader { geo in
            let extent = (horizontal ? geo.size.width : geo.size.height) - 6
            let low: CGFloat = horizontal ? 310 : 215
            let high = max(low, extent - (horizontal ? 520 : 140))
            let pos = min(high, max(low, extent * fraction))
            if horizontal {
                HStack(spacing: 0) {
                    first.frame(width: pos)
                    handle(extent, pos, low, high).frame(width: 6)
                    second.frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    first.frame(height: pos)
                    handle(extent, pos, low, high).frame(height: 6)
                    second.frame(maxHeight: .infinity)
                }
            }
        }
    }

    private func handle(_ extent: CGFloat, _ pos: CGFloat, _ low: CGFloat, _ high: CGFloat) -> some View {
        Color.rule.opacity(hovered || initial != nil ? 1 : 0.45)
            .overlay {
                Capsule().fill(hovered || initial != nil ? Color.lightBlue : Color.quiet.opacity(0.6))
                    .frame(width: horizontal ? 2 : 32, height: horizontal ? 32 : 2)
            }
            .contentShape(Rectangle())
            .onHover { inside in
                hovered = inside
                if inside { (horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push() }
                else { NSCursor.pop() }
            }
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    if initial == nil { initial = pos }
                    let delta = horizontal ? drag.translation.width : drag.translation.height
                    fraction = min(high, max(low, (initial ?? pos) + delta)) / max(1, extent)
                }.onEnded { _ in initial = nil })
    }
}
