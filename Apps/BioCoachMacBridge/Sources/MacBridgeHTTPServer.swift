import BioCoachCoach
import Foundation
import Network

struct MacBridgeHTTPServer {
    private static let port: NWEndpoint.Port = 8765
    private let listener: NWListener

    init(service: MacBridgeService, onState: @escaping @Sendable (NWListener.State) -> Void) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: Self.port)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        let queue = DispatchQueue(label: "dev.biocoach.bridge.listener")
        listener.newConnectionLimit = 8
        listener.stateUpdateHandler = onState
        listener.newConnectionHandler = { [weak listener] connection in
            connection.stateUpdateHandler = { [weak listener] state in
                if case .cancelled = state, let listener {
                    listener.newConnectionLimit += 1
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + .seconds(40)) { connection.cancel() }
            Self.receive(connection, service: service, buffer: Data())
        }
        listener.start(queue: queue)
    }

    func stop() {
        listener.cancel()
    }

    private static func receive(_ connection: NWConnection, service: MacBridgeService, buffer: Data) {
        let remaining = MacBridgeHTTPMessage.maxBytes + 1 - buffer.count
        connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { data, _, complete, error in
            guard error == nil else {
                connection.cancel()
                return
            }
            let request = buffer + (data ?? Data())
            do {
                if let message = try MacBridgeHTTPMessage.parse(request) {
                    respond(connection, service: service, message: message)
                } else if complete {
                    send(connection, statusCode: 400)
                } else {
                    receive(connection, service: service, buffer: request)
                }
            } catch {
                send(connection, statusCode: 400)
            }
        }
    }

    private static func respond(
        _ connection: NWConnection,
        service: MacBridgeService,
        message: MacBridgeHTTPMessage
    ) {
        Task {
            let response = await service.respond(
                path: message.path,
                authorization: message.authorization,
                body: message.body
            )
            send(connection, statusCode: response.statusCode, body: response.body)
        }
    }

    private static func send(_ connection: NWConnection, statusCode: Int, body: Data = Data()) {
        let response = MacBridgeHTTPMessage.response(statusCode: statusCode, body: body)
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }
}
