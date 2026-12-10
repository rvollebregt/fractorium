import Darwin
import Foundation

public enum UnixSocketError: Error, Equatable {
    case pathTooLong(String)
    case system(String, Int32)
}

public enum UnixSocket {
    static func address(_ path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.utf8.count < capacity else { throw UnixSocketError.pathTooLong(path) }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            path.utf8CString.withUnsafeBytes { buffer.copyMemory(from: $0) }
        }
        return address
    }

    static func withAddress<T>(_ path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) throws -> T {
        var address = try address(path)
        return withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    static func makeSocket() throws -> Int32 {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw UnixSocketError.system("socket", errno) }
        disableSigPipe(descriptor)
        return descriptor
    }

    static func disableSigPipe(_ descriptor: Int32) {
        var enabled: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
    }

    public static func isListening(path: String) -> Bool {
        guard let descriptor = try? makeSocket() else { return false }
        defer { close(descriptor) }
        return (try? withAddress(path) { connect(descriptor, $0, $1) }) == 0
    }

    static func readAll(_ descriptor: Int32) -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            if count <= 0 { break }
            data.append(contentsOf: buffer[0..<count])
        }
        return data
    }

    static func writeAll(_ descriptor: Int32, _ data: Data) {
        data.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let written = write(descriptor, raw.baseAddress!.advanced(by: offset), raw.count - offset)
                if written <= 0 { return }
                offset += written
            }
        }
    }

    public static func request(path: String, payload: Data) throws -> Data {
        let descriptor = try makeSocket()
        defer { close(descriptor) }
        let result = try withAddress(path) { connect(descriptor, $0, $1) }
        guard result == 0 else { throw UnixSocketError.system("connect", errno) }
        writeAll(descriptor, payload)
        shutdown(descriptor, SHUT_WR)
        return readAll(descriptor)
    }
}

public final class UnixSocketServer: @unchecked Sendable {
    public typealias Handler = @Sendable (Data) async -> Data

    private let path: String
    private let descriptor: Int32
    private let handler: Handler
    private let lock = NSLock()
    private var running = true

    public init(path: String, handler: @escaping Handler) throws {
        self.path = path
        self.handler = handler
        try FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        unlink(path)
        descriptor = try UnixSocket.makeSocket()
        guard try UnixSocket.withAddress(path, { bind(descriptor, $0, $1) }) == 0, listen(descriptor, 8) == 0 else {
            close(descriptor)
            throw UnixSocketError.system("bind", errno)
        }
        chmod(path, 0o600)
        Thread.detachNewThread { [self] in acceptLoop() }
    }

    public func stop() {
        lock.withLock { running = false }
        shutdown(descriptor, SHUT_RDWR)
        close(descriptor)
        unlink(path)
    }

    private var isRunning: Bool { lock.withLock { running } }

    private func acceptLoop() {
        while isRunning {
            let client = accept(descriptor, nil, nil)
            guard client >= 0 else { continue }
            UnixSocket.disableSigPipe(client)
            let handler = handler
            Task.detached {
                let request = UnixSocket.readAll(client)
                if !request.isEmpty {
                    UnixSocket.writeAll(client, await handler(request))
                }
                close(client)
            }
        }
    }
}
