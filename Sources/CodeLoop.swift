import SwiftUI

@main
struct CodeLoop: App {
    @StateObject private var session = Session()
    var body: some Scene {
        Window("CodeLoop", id: "practice") {
            RootView(session: session)
                .frame(minWidth: 900, minHeight: 620)
                .background(Color.base)
                .preferredColorScheme(.dark)
                .tint(Color.accent)
                .task {
                    if session.readOnly && session.message == nil { await session.loadLibrary() }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    session.stop()
                }
                .onDisappear { session.stop() }
        }.defaultSize(width: 1200, height: 780)
    }
}

private struct FormState: Identifiable {
    let id = UUID()
    let draft: Problem
    let resume: Bool
}

struct RootView: View {
    @ObservedObject var session: Session
    @State private var form: FormState?
    private let checkpoint = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    private func showForm(addExample: Bool) {
        let resume = session.clock.running
        session.pause()
        var draft = session.current ?? Problem()
        if addExample { draft.examples.append(Example()) }
        form = FormState(draft: draft, resume: resume)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let message = session.message {
                HStack {
                    Text(message).foregroundStyle(Color.fail)
                    if session.readOnly { Button("다시 불러오기", action: session.reload) }
                    else { Button("다시 저장", action: session.save) }
                }.padding(12)
            }
            if session.loading {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("문제 폴더를 읽고 있습니다").font(.headline)
                    Text("macOS에서 문서 폴더 접근을 요청하면 허용해 주세요.")
                        .foregroundStyle(Color.quiet)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let problem = session.current {
                Workspace(session: session, problem: problem, edit: showForm)
            } else {
                LibraryView(session: session) { showForm(addExample: false) }
            }
        }
        .onReceive(checkpoint) { _ in if session.clock.running { session.save() } }
        .sheet(item: $form) { state in
            Registration(draft: state.draft, editing: session.current != nil) {
                form = nil
                if state.resume { session.toggle() }
            } submit: { problem in
                session.submitForm(problem)
                form = nil
            }.interactiveDismissDisabled()
        }
    }
}
