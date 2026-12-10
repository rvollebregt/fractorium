import Foundation

public final class PreviewRenderer: @unchecked Sendable {
    public enum Event: Sendable {
        case frame(RenderPass)
        case failed(String)
    }

    private struct Job {
        let flame: Flame
        let impact: RenderImpact
    }

    private let renderer: FlameRenderer
    private let maxDimension: Int
    private let maxSubBatches: Int
    private let onEvent: @Sendable (Event) -> Void
    private let queue = DispatchQueue(label: "org.fractorium.preview", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: Job?
    private var running = false
    private var cancelled = false

    public init(kind: FlameRenderer.Kind, backend: GpuBackend = FractoriumEngine.gpuBackend, maxDimension: Int = 1280, onEvent: @escaping @Sendable (Event) -> Void) throws {
        renderer = try FlameRenderer(kind: kind, backend: backend)
        self.maxDimension = maxDimension
        maxSubBatches = kind == .gpu ? 4 : 5
        self.onEvent = onEvent
    }

    public var deviceName: String { renderer.deviceName }
    public var kind: FlameRenderer.Kind { renderer.kind }
    public var backend: GpuBackend? { renderer.backend }
    public var maxSize: Int { maxDimension }
    public var usesDoublePrecision: Bool { renderer.usesDoublePrecision }

    public func show(_ flame: Flame, impact: RenderImpact = .fullRender) {
        guard !lock.withLock({ cancelled }) else { return }
        let job = Job(flame: flame.fitted(within: maxDimension), impact: impact)
        let wasRunning = lock.withLock {
            pending = merged(pending, with: job)
            defer { running = true }
            return running
        }
        if wasRunning {
            renderer.abort()
        } else {
            queue.async { self.runLoop() }
        }
    }

    private func merged(_ existing: Job?, with job: Job) -> Job {
        guard let existing else { return job }
        return Job(flame: job.flame, impact: max(existing.impact, job.impact))
    }

    private func runLoop() {
        var active = false
        var subBatches = 1
        while true {
            if stopIfCancelled() { return }
            if let job = takePending() {
                renderer.setFlame(job.flame, impact: job.impact)
                active = true
                subBatches = 1
            }
            guard active else {
                if stopIfIdle() { return }
                continue
            }
            active = renderPass(subBatches: subBatches)
            subBatches = min(subBatches + 1, maxSubBatches)
        }
    }

    private func renderPass(subBatches: Int) -> Bool {
        do {
            let pass = try renderer.step(subBatches: subBatches)
            onEvent(.frame(pass))
            return !pass.finished
        } catch FractoriumError.renderFailed(let message) where message == FlameRenderer.abortedMessage {
            return true
        } catch {
            onEvent(.failed(String(describing: error)))
            return false
        }
    }

    private func takePending() -> Job? {
        lock.withLock {
            defer { pending = nil }
            return pending
        }
    }

    public func cancel() {
        lock.withLock {
            cancelled = true
            pending = nil
        }
        renderer.abort()
    }

    private func stopIfCancelled() -> Bool {
        lock.withLock {
            guard cancelled else { return false }
            running = false
            return true
        }
    }

    private func stopIfIdle() -> Bool {
        lock.withLock {
            guard pending == nil else { return false }
            running = false
            return true
        }
    }
}
