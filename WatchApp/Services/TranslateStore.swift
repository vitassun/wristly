import Foundation
import SwiftUI

@MainActor
final class TranslateStore: ObservableObject {
    @Published private(set) var query = ""
    @Published private(set) var result = ""
    @Published private(set) var busy = false
    @Published var error: String?
    private var task: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?
    private var pendingDelta = ""
    private var lastDeltaFlush: ContinuousClock.Instant?
    private var generation = UUID()

    func translate(_ text: String, settings: SettingsStore) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !trimmed.isEmpty else { return }
        guard trimmed.utf16.count <= 4_000 else { error = "内容最多 4000 字符"; return }
        do {
            let connection = try settings.connection()
            query = trimmed
            run(connection, text: trimmed)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func retry(settings: SettingsStore) {
        guard !busy, !query.isEmpty else { return }
        do {
            let connection = try settings.connection()
            run(connection, text: query)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func run(_ connection: Connection, text: String) {
        let id = UUID()
        generation = id
        busy = true
        error = nil
        result = ""
        pendingDelta = ""
        lastDeltaFlush = nil
        flushTask?.cancel()
        flushTask = nil
        let payload = [WireMessage(role: "user", content: text)]
        task = Task {
            do {
                try await ChatAPI().stream(connection: connection, messages: payload, mode: "translate") { [weak self] name, event in
                    guard let self, self.generation == id else { return }
                    switch name {
                    case "delta":
                        guard let chunk = event.text, !chunk.isEmpty else { return }
                        self.enqueueDelta(chunk, for: id)
                    case "done":
                        self.flushPendingDelta(for: id)
                    default: break
                    }
                }
            } catch {
                guard generation == id else { return }
                flushPendingDelta(for: id)
                self.error = Task.isCancelled ? "已停止" : error.localizedDescription
            }
            guard generation == id else { return }
            flushPendingDelta(for: id)
            busy = false
        }
    }

    private func enqueueDelta(_ text: String, for id: UUID) {
        pendingDelta += text
        let now = ContinuousClock.now
        let ready = lastDeltaFlush.map { $0.duration(to: now) >= .milliseconds(100) } ?? true
        if ready {
            flushPendingDelta(for: id)
        } else if flushTask == nil {
            flushTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                self?.flushPendingDelta(for: id)
            }
        }
    }

    private func flushPendingDelta(for id: UUID) {
        flushTask?.cancel()
        flushTask = nil
        guard generation == id, !pendingDelta.isEmpty else { return }
        result += pendingDelta
        pendingDelta = ""
        lastDeltaFlush = ContinuousClock.now
    }

    func stop() { task?.cancel() }

    func clear() {
        generation = UUID()
        task?.cancel(); task = nil
        flushTask?.cancel(); flushTask = nil
        pendingDelta = ""; lastDeltaFlush = nil
        busy = false; query = ""; result = ""; error = nil
    }
}
