/// Counts the pieces of work that are under way, so that one can wait for all of them.
@MainActor final class Work {
    private var count = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func begin() { count += 1 }

    func end() {
        count -= 1
        guard count == 0 else { return }
        for continuation in waiting { continuation.resume() }
        waiting = []
    }

    func finish() async {
        while count > 0 { await withCheckedContinuation { waiting.append($0) } }
    }
}
