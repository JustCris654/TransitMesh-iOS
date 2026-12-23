import Foundation
import SwiftProtobuf
import Synchronization
import Testing

@testable import Backend

/// A server that gives prepared answers, one for each request in their order. The clients are the real ones.
final class FakeServer: Sendable {
    enum Answer: Sendable {
        /// A file of `Recorded`, as it came from the network.
        case recorded(String)
        /// The same, of the address server.
        case recordedAddresses(String)
        case message(any Message)
        case error(status: Int, code: String?, message: String)
        case http(status: Int, type: String, body: Data)
        case failure(URLError.Code)
        /// Never comes: the request waits until it is cancelled.
        case silence

        /// Of a server that runs without some feeds.
        static func info(missing feeds: [String] = []) -> Answer {
            .message(
                Transitmesh_V1_GetInfoResponse.with {
                    $0.bbox = merano.wire
                    $0.timezone = "Europe/Rome"
                    $0.unavailableFeeds = feeds
                })
        }
    }

    private struct State {
        var answers: [Answer]
        var requests: [URLRequest] = []
        var bodies: [Data] = []
        var cancelled = 0
    }

    private let state: Mutex<State>
    private let info: Answer
    let client: BackendClient
    var addresses: AddressClient { AddressClient(server: client.server, session: client.session) }

    /// `info`: the answer to every `GetInfo`, which the store asks next to the places. It is not one of the requests.
    init(_ answers: Answer..., info: Answer = .info()) {
        state = Mutex(State(answers: answers))
        self.info = info
        let host = "test-\(UUID().uuidString.lowercased())"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeConnection.self]
        client = BackendClient(server: URL(string: "http://\(host)")!, session: URLSession(configuration: configuration))
        FakeConnection.servers.withLock { $0[host] = self }
    }

    var methods: [String] { state.withLock { $0.requests.map { $0.url!.lastPathComponent } } }
    var requests: [URLRequest] { state.withLock { $0.requests } }
    var cancelled: Int { state.withLock { $0.cancelled } }

    /// What the client asked in its request number `index`.
    func question<Question: Message>(_ index: Int, as: Question.Type = Question.self) throws -> Question {
        try Question(serializedBytes: state.withLock { $0.bodies[index] }.dropFirst(5))
    }

    /// What was asked in the address of the request number `index`.
    func parameters(_ index: Int) -> [String: String] {
        let items = URLComponents(url: requests[index].url!, resolvingAgainstBaseURL: false)!.queryItems!
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
    }

    func waitForRequests(_ count: Int) async throws {
        while state.withLock({ $0.requests.count }) < count { try await Task.sleep(for: .milliseconds(1)) }
    }

    /// Soon: a request that nobody stops ends as well, after its timeout of 10 seconds.
    func waitForCancelled(_ count: Int) async throws {
        let start = ContinuousClock.now
        while cancelled < count { try await Task.sleep(for: .milliseconds(1)) }
        #expect(.now - start < .seconds(5))
    }

    fileprivate func receive(_ request: URLRequest, body: Data) -> Answer {
        if request.url?.lastPathComponent == "GetInfo" { return info }
        return state.withLock {
            $0.requests.append(request)
            $0.bodies.append(body)
            return $0.answers.isEmpty ? .failure(.badServerResponse) : $0.answers.removeFirst()
        }
    }

    fileprivate func stopped() { state.withLock { $0.cancelled += 1 } }
}

private final class FakeConnection: URLProtocol {
    static let servers = Mutex<[String: FakeServer]>([:])
    private var isWaiting = false
    private var server: FakeServer? { Self.servers.withLock { $0[request.url?.host() ?? ""] } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        switch server!.receive(request, body: request.httpBodyStream.map(Data.init(reading:)) ?? Data()) {
        case .recorded(let name):
            answer(body: recorded(name))
        case .recordedAddresses(let name):
            answer(type: "application/json; charset=utf-8", body: recorded(name, "json"))
        case .message(let message):
            answer(body: frame(try! message.serializedBytes()) + frame(Data("grpc-status:0\r\n".utf8), flags: 0x80))
        case .error(let status, let code, let message):
            // As the backend does: no body, and the trailers among the headers.
            answer(headers: ["grpc-status": "\(status)", "grpc-message": message, "tm-error-code": code].compactMapValues { $0 })
        case .http(let status, let type, let body):
            answer(status: status, type: type, body: body)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .silence:
            isWaiting = true
        }
    }

    override func stopLoading() {
        if isWaiting { server?.stopped() }
    }

    private func answer(
        status: Int = 200, type: String = "application/grpc-web+proto", headers: [String: String] = [:], body: Data = Data()
    ) {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: headers.merging(["content-type": type]) { first, _ in first })!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

func recorded(_ name: String, _ kind: String = "grpc") -> Data {
    try! Data(contentsOf: Bundle.module.url(forResource: "Recorded/\(name)", withExtension: kind)!)
}

func frame(_ content: Data, flags: UInt8 = 0) -> Data {
    withUnsafeBytes(of: UInt32(content.count).bigEndian) { Data([flags]) + $0 } + content
}

extension Data {
    fileprivate init(reading stream: InputStream) {
        self.init()
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { append(contentsOf: buffer[..<count]) }
    }
}

/// The message in a file of `Recorded`, to change it into a case that the real data does not have.
func message<Answer: Message>(recorded name: String) async throws -> Answer {
    try await FakeServer(.recorded(name)).client.call("Recorded/Answer", Transitmesh_V1_GetInfoRequest())
}
