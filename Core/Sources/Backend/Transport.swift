import Domain
import Foundation
import SwiftProtobuf
import os

let log = Logger(subsystem: "TransitMesh", category: "backend")

/// Unary gRPC-web: https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-WEB.md
extension BackendClient {
    /// `method`: such as `PlannerService/Plan`. `timeout`: how long the server may be silent.
    @concurrent
    func call<Answer: Message>(
        _ method: String, _ question: some Message, timeout: TimeInterval = 10, as: Answer.Type = Answer.self
    ) async throws -> Answer {
        var request = URLRequest(url: server.appending(path: "transitmesh.v1.\(method)"), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/grpc-web+proto", forHTTPHeaderField: "content-type")
        request.setValue("gzip", forHTTPHeaderField: "grpc-accept-encoding")
        return try await logged(method) {
            request.httpBody = Frame.write(try question.serializedBytes())
            let (body, response) = try await session.answer(to: request)
            return try Answer(serializedBytes: try message(in: body, of: response))
        }
    }
}

/// Gives to every failure the form that the clients promise: a `BackendError`, or a `CancellationError`.
func logged<Answer>(_ question: String, _ ask: () async throws -> Answer) async throws -> Answer {
    do {
        return try await ask()
    } catch {
        // Whatever went wrong, a cancelled question has no failure to show.
        try Task.checkCancellation()
        let failure = error as? BackendError ?? .broken("\(error)")
        log.error("\(question, privacy: .public): \(String(describing: failure), privacy: .public)")
        throw failure
    }
}

extension URLSession {
    /// A lost connection is tried once more: every call only reads, so it can be repeated.
    func answer(to request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (body, response): (Data, URLResponse)
            do {
                (body, response) = try await data(for: request)
            } catch let error as URLError where error.code == .networkConnectionLost {
                (body, response) = try await data(for: request)
            }
            try Task.checkCancellation()
            guard let response = response as? HTTPURLResponse else { throw BackendError.unreachable }
            return (body, response)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .callIsActive:
                throw BackendError.offline
            case .badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection:
                throw BackendError.broken("\(request.url?.host() ?? ""): \(error.localizedDescription)")
            default:
                throw BackendError.unreachable
            }
        }
    }
}

extension BackendClient {
    private func message(in body: Data, of response: HTTPURLResponse) throws -> Data {
        // The page of a proxy or of the login of a Wi-Fi is not an answer of the backend.
        guard response.value(forHTTPHeaderField: "content-type")?.hasPrefix("application/grpc-web") == true,
            let frames = Frame.read(body)
        else { throw BackendError.unreachable }

        // An error without a message has the trailers in the HTTP headers.
        let trailers = try frames.first { $0.isTrailers }?.trailers()
        func trailer(_ name: String) -> String? { trailers?[name] ?? response.value(forHTTPHeaderField: name) }
        guard let status = trailer("grpc-status") else { throw BackendError.unreachable }
        guard status == "0" else {
            let text = trailer("grpc-message") ?? ""
            let code = trailer("tm-error-code")
            log.error("grpc-status \(status, privacy: .public) \(code ?? "", privacy: .public)")
            throw BackendError(status: status, code: code, message: text.removingPercentEncoding ?? text)
        }
        guard let message = frames.first(where: { !$0.isTrailers }) else { throw BackendError.broken("no message") }
        return try message.content()
    }
}

extension BackendError {
    /// `code`: of the contract. The errors of the gRPC layer itself have none.
    fileprivate init(status: String, code: String?, message: String) {
        switch (code, status) {
        case ("outside_coverage", _):
            self = .outsideCoverage(
                message.hasPrefix("origin") ? .origin : message.hasPrefix("destination") ? .destination : nil)
        case ("date_out_of_range", _): self = .dateOutOfRange(message.daysOfTimetables)
        case ("not_ready", _): self = .starting
        case ("graph_unavailable", _): self = .timetablesUnavailable
        case ("not_found", _), (nil, "5"): self = .notFound
        case (nil, "12"): self = .unsupported
        // Cancelled, unknown, deadline exceeded, resource exhausted, internal, unavailable: trouble of the server, or of
        // a proxy in front of it, that passes.
        case ("internal", _), (nil, "1"), (nil, "2"), (nil, "4"), (nil, "8"), (nil, "13"), (nil, "14"): self = .unreachable
        default: self = .broken("\(code ?? "status \(status)"): \(message)")
        }
    }
}

extension String {
    /// In "... outside the timetable validity 2026-11-20..2027-01-22, 2026-10-28..2027-04-30": the days of some feeds.
    fileprivate var daysOfTimetables: ClosedRange<String>? {
        let days = matches(of: /(\d{4}-\d\d-\d\d)\.\.(\d{4}-\d\d-\d\d)/)
        guard let first = days.map(\.1).min(), let last = days.map(\.2).max(), first <= last else { return nil }
        return String(first)...String(last)
    }
}

/// A flag, the length in four bytes, the content.
private struct Frame {
    var flags: UInt8
    var bytes: Data

    var isTrailers: Bool { flags & 0x80 != 0 }

    static func write(_ message: Data) -> Data {
        var frame = Data([0])
        withUnsafeBytes(of: UInt32(message.count).bigEndian) { frame.append(contentsOf: $0) }
        return frame + message
    }

    /// `nil` when the body is cut.
    static func read(_ body: Data) -> [Frame]? {
        var frames: [Frame] = []
        var rest = body
        while let flags = rest.popFirst() {
            guard rest.count >= 4 else { return nil }
            let length = rest.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            rest = rest.dropFirst(4)
            guard rest.count >= length else { return nil }
            frames.append(Frame(flags: flags, bytes: rest.prefix(length)))
            rest = rest.dropFirst(length)
        }
        return frames
    }

    func content() throws -> Data {
        guard flags & 1 != 0 else { return bytes }
        guard let content = bytes.gunzipped() else { throw BackendError.broken("gzip") }
        return content
    }

    func trailers() throws -> [String: String] {
        var trailers: [String: String] = [:]
        for line in String(decoding: try content(), as: UTF8.self).split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            trailers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return trailers
    }
}

extension Data {
    /// One gzip member (RFC 1952). The system unpacks what is inside, but does not read its header.
    fileprivate func gunzipped() -> Data? {
        guard count >= 18, starts(with: [0x1F, 0x8B, 8]) else { return nil }
        let flags = self[startIndex + 3]
        let size = suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        var rest = dropFirst(10).dropLast(8)
        func skipText() {
            rest = rest.drop { $0 != 0 }.dropFirst()
        }
        if flags & 4 != 0 {
            let length = rest.prefix(2).reversed().reduce(0) { $0 << 8 | Int($1) }
            rest = rest.dropFirst(2 + length)
        }
        if flags & 8 != 0 { skipText() }
        if flags & 16 != 0 { skipText() }
        if flags & 2 != 0 { rest = rest.dropFirst(2) }
        guard let content = try? (rest as NSData).decompressed(using: .zlib), content.length == size else { return nil }
        return content as Data
    }
}
