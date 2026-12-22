import Foundation
import Network
import NotchCore

public nonisolated enum AgentSignal: Sendable {
    case message(AgentMessage)
    /// The hook that asked is gone, so nobody waits for an answer any more.
    case withdrawn(AgentRequest.ID)
    /// The agent's process ended, with or without saying goodbye.
    case processEnded(pid_t)
    case limits(AgentKind, [AgentLimit])
}

/// Where agents report to.
@MainActor public protocol AgentLink: AnyObject {
    func start(_ receive: @escaping (AgentSignal) -> Void) async throws
    func stop()
    func answer(_ request: AgentRequest, _ decision: AgentDecision)
}

/// A socket file only this account can open. No network port, so nothing outside this Mac can reach it.
///
/// The hook sends one line of JSON about itself with the length of what follows, then its input as it
/// got it. A hook that asks keeps the connection open until it is answered or ended.
public final class SocketAgentLink: AgentLink {
    public nonisolated enum Failure: LocalizedError {
        case pathTooLong, notReady
        public var errorDescription: String? {
            self == .pathTooLong ? "The folder’s path is too long for a socket." : "Unable to listen for agents."
        }
    }
    private nonisolated struct Packet: Sendable { let id: UUID, header: Data, payload: Data, waits: Bool }
    private nonisolated struct Reading: Sendable { var message: AgentMessage?, limits: (agent: AgentKind, all: [AgentLimit])? }
    private nonisolated static let largest = 32 << 20

    private let path: String
    private var listener: NWListener?
    private var open: [UUID: NWConnection] = [:]
    private var processes: [pid_t: any DispatchSourceProcess] = [:]
    private var packets: AsyncStream<Packet>.Continuation?
    private var reader: Task<Void, Never>?
    private var receive: ((AgentSignal) -> Void)?

    /// - Parameter path: the hook looks for `agents.sock` in the app's own folder.
    public init(path: URL) { self.path = path.path }

    public func start(_ receive: @escaping (AgentSignal) -> Void) async throws {
        stop()
        guard path.utf8.count < 104 else { throw Failure.pathTooLong }
        let folder = URL(filePath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Also when it was there before, so nobody else gets in before the socket has its own permissions.
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        // Left behind by a copy that did not end properly.
        unlink(path)
        let options = NWParameters(tls: nil, tcp: NWProtocolTCP.Options())
        options.requiredLocalEndpoint = .unix(path: path)
        let listener = try NWListener(using: options)
        self.listener = listener
        self.receive = receive
        let (stream, continuation) = AsyncStream<Packet>.makeStream()
        packets = continuation
        // One at a time, so messages keep their order while the reading happens off the main thread.
        reader = Task { [weak self] in
            for await packet in stream {
                let reading = await Self.read(packet)
                if let limits = reading.limits { self?.receive?(.limits(limits.agent, limits.all)) }
                self?.deliver(reading.message, packet)
            }
        }
        listener.newConnectionHandler = { [weak self] connection in MainActor.assumeIsolated { self?.accept(connection) } }
        let states = AsyncStream<NWListener.State> { states in listener.stateUpdateHandler = { states.yield($0) } }
        listener.start(queue: .main)
        for await state in states {
            switch state {
            case .ready:
                chmod(path, 0o600)
                return
            case .failed(let error): stop(); throw error
            case .cancelled: throw Failure.notReady
            default: continue
            }
        }
        throw Failure.notReady
    }

    public func stop() {
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        packets?.finish()
        reader?.cancel()
        receive = nil
        // Closing without a word leaves every question to the agent's own window.
        open.values.forEach { $0.cancel() }
        open = [:]
        processes.values.forEach { $0.cancel() }
        processes = [:]
        unlink(path)
    }

    public func answer(_ request: AgentRequest, _ decision: AgentDecision) {
        guard let connection = open.removeValue(forKey: request.id) else { return }
        guard let reply = AgentFormat.reply(decision, to: request) else { return connection.cancel() }
        connection.send(content: reply, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        let id = UUID()
        open[id] = connection
        connection.start(queue: .main)
        read(connection, id, Data())
    }

    private func read(_ connection: NWConnection, _ id: UUID, _ sofar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isDone, error in
            MainActor.assumeIsolated {
                guard let self, self.open[id] != nil else { return }
                let all = sofar + (data ?? Data())
                if let packet = Self.packet(id, all) {
                    self.packets?.yield(packet)
                    if packet.waits { self.waitForEnd(connection, id) } else { self.drop(id) }
                } else if isDone || error != nil || all.count > Self.largest {
                    self.drop(id)
                } else {
                    self.read(connection, id, all)
                }
            }
        }
    }

    /// The hook sends nothing more. Hearing from it again means that it is gone.
    private func waitForEnd(_ connection: NWConnection, _ id: UUID) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64) { [weak self] _, _, _, _ in
            MainActor.assumeIsolated {
                guard let self, self.open[id] != nil else { return }
                self.drop(id)
                self.receive?(.withdrawn(id))
            }
        }
    }

    private func drop(_ id: UUID) { open.removeValue(forKey: id)?.cancel() }

    private nonisolated static func packet(_ id: UUID, _ all: Data) -> Packet? {
        guard let end = all.firstIndex(of: UInt8(ascii: "\n")),
              let head = try? JSONSerialization.jsonObject(with: all[..<end]) as? [String: Any],
              let length = head["length"] as? Int, length >= 0, length <= largest,
              all.endIndex - end - 1 >= length else { return nil }
        return Packet(id: id, header: Data(all[..<end]), payload: Data(all[(end + 1)...].prefix(length)), waits: head["waits"] as? Bool ?? false)
    }

    @concurrent private nonisolated static func read(_ packet: Packet) async -> Reading {
        let head = (try? JSONSerialization.jsonObject(with: packet.header)) as? [String: Any]
        if head?["limits"] as? Bool == true {
            let found = LimitFormat.claude(packet.payload)
            return Reading(limits: found.isEmpty ? nil : (.claude, found))
        }
        var reading = Reading(message: AgentFormat.message(id: packet.id, header: packet.header, payload: packet.payload))
        if reading.message?.agent == .codex, let file = LimitFormat.codexFile(packet.payload),
           let found = LimitFormat.end(of: file).flatMap(LimitFormat.codex) { reading.limits = (.codex, found) }
        return reading
    }

    private func deliver(_ message: AgentMessage?, _ packet: Packet) {
        guard let receive, let message else { return drop(packet.id) }
        if case .asks = message.event {
            // It ended while its message was being read.
            guard packet.waits, open[packet.id] != nil else { return drop(packet.id) }
        } else {
            drop(packet.id)
        }
        receive(.message(message))
        if let process = message.process { watch(process) }
    }

    /// Waits for the kernel to say so. Nothing polls.
    private func watch(_ process: pid_t) {
        guard processes[process] == nil, process > 1 else { return }
        let source = DispatchSource.makeProcessSource(identifier: process, eventMask: .exit, queue: .main)
        source.setEventHandler { @Sendable [weak self] in MainActor.assumeIsolated { self?.ended(process) } }
        processes[process] = source
        source.activate()
        // Already gone before the watch began.
        if kill(process, 0) != 0, errno == ESRCH { ended(process) }
    }

    private func ended(_ process: pid_t) {
        guard let source = processes.removeValue(forKey: process) else { return }
        source.cancel()
        receive?(.processEnded(process))
    }
}
