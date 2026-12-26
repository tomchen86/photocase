#if os(macOS)
    import AppKit
    import Observation
    import PhotocaseAppModel

    /// Lets the app end once the model says that nothing is lost by it, or that a person agreed (EDITING-12.1).
    @MainActor final class Quitting: NSObject, NSApplicationDelegate {
        var model: AppModel?

        func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
            guard let model else { return .terminateNow }
            model.quit()
            Task {
                for await state in Observations({ (isQuitting: model.isQuitting, question: model.question) }) {
                    guard state.isQuitting else { break }
                    if let question = state.question, !isSeen(in: app) { model.answer(agree: ask(question)) }
                }
                app.reply(toApplicationShouldTerminate: model.quits)
            }
            return .terminateLater
        }

        /// Whether the window can ask, which is closed where the app ends by that.
        private func isSeen(in app: NSApplication) -> Bool {
            app.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) }
        }

        private func ask(_ question: Question) -> Bool {
            let alert = NSAlert()
            alert.messageText = question.title
            alert.informativeText = question.text
            alert.addButton(withTitle: String(localized: "取消"))
            alert.addButton(withTitle: question.agree)
            return alert.runModal() == .alertSecondButtonReturn
        }
    }
#endif
