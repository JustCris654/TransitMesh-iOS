#if DEBUG
    import Foundation
    import Synchronization

    /// What the UI tests ask with launch arguments.
    enum TestHooks {
        /// `-openPage <json of a Page>`: opens a page without a tap on the map.
        static var page: Page? {
            argument("-openPage").flatMap { try? JSONDecoder().decode(Page.self, from: Data($0.utf8)) }
        }

        /// `recordedAnswers` in the environment, the content of each file in base 64: the answers are those that the tests
        /// of Core use and not from the network. An app in the simulator may not read them from the folder of the project.
        nonisolated static let answers: [String: Data]? = ProcessInfo.processInfo.environment["recordedAnswers"]
            .flatMap { try? JSONDecoder().decode([String: Data].self, from: Data($0.utf8)) }

        /// `-answersOnce`: the server answers each question once, then it cannot be reached.
        nonisolated static let answersOnce = ProcessInfo.processInfo.arguments.contains("-answersOnce")

        static let session: URLSession = {
            guard answers != nil else { return .shared }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [RecordedServer.self]
            return URLSession(configuration: configuration)
        }()

        nonisolated static func argument(_ name: String) -> String? {
            let arguments = ProcessInfo.processInfo.arguments
            return arguments.firstIndex(of: name).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
    }

    private nonisolated final class RecordedServer: URLProtocol {
        private static let files = [
            "ListDepartures": "board", "GetTrip": "trip", "ListPlacesInBbox": "places-2", "SearchStops": "search",
            "ListVehiclePositions": "vehicles", "Plan": "journeys", "GetPlaces": "places-holding", "GetInfo": "info",
        ]

        private static let answered = Mutex<Set<String>>([])

        /// From the time of the recording to now, in whole minutes: the first departure of the board leaves soon.
        private static let shift: TimeInterval = {
            guard let board = message("board"), let range = board.firstRange(of: time),
                let first = try? Date(String(board[range]), strategy: .iso8601)
            else { return 0 }
            return (first.distance(to: .now) / 60).rounded() * 60 + 120
        }()

        private static var time: Regex<Substring> { /\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d/ }

        override static func canInit(with request: URLRequest) -> Bool { true }
        override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}

        override func startLoading() {
            let method = request.url?.lastPathComponent ?? ""
            let isNew = Self.answered.withLock { $0.insert(method).inserted }
            guard isNew || !TestHooks.answersOnce, let url = request.url, let message = Self.files[method].flatMap(Self.message),
                let response = HTTPURLResponse(
                    url: url, statusCode: 200, httpVersion: nil, headerFields: ["content-type": "application/grpc-web+proto"])
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
                return
            }
            // A time keeps its length, so the message stays valid.
            let current = message.replacing(Self.time) { match in
                guard let date = try? Date(String(match.output), strategy: .iso8601) else { return String(match.output) }
                let style = Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: TimeZone(secondsFromGMT: 3600) ?? .gmt)
                return date.addingTimeInterval(Self.shift).formatted(style)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Self.frame(current, flags: 0) + Self.frame("grpc-status:0\r\n", flags: 0x80))
            client?.urlProtocolDidFinishLoading(self)
        }

        /// The message in the first frame of a file, one character for each byte.
        private static func message(_ file: String) -> String? {
            guard let answer = TestHooks.answers?[file], answer.count > 23 else { return nil }
            let size = answer[1..<5].reduce(0) { $0 << 8 | Int($1) }
            // Without the header and the end of gzip, which Foundation does not know.
            let deflated = answer[15..<(5 + size - 8)]
            return (try? (Data(deflated) as NSData).decompressed(using: .zlib))
                .flatMap { String(data: $0 as Data, encoding: .isoLatin1) }
        }

        private static func frame(_ content: String, flags: UInt8) -> Data {
            let bytes = content.data(using: .isoLatin1) ?? Data()
            return Data([flags]) + withUnsafeBytes(of: UInt32(bytes.count).bigEndian) { Data($0) } + bytes
        }
    }
#endif
