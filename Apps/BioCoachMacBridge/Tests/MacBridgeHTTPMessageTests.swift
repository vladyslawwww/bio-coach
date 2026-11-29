import Foundation
import Testing

// WHITEBOX: Feed literal HTTP bytes through the listener's framing seam without opening a socket.
@testable import BioCoachMacBridge

struct MacBridgeHTTPMessageTests {
    @Test("AC-1 complete HTTP frames retain authorization and pass only the body to the handler")
    func fragmentedRequest() throws {
        let headers = "POST /coach HTTP/1.1\r\nAuthorization: Bearer sample\r\nContent-Length: 2\r\n\r\n"
        #expect(try MacBridgeHTTPMessage.parse(Data("\(headers){".utf8)) == nil)
        let parsed = try MacBridgeHTTPMessage.parse(Data("\(headers){}".utf8))
        let message = try #require(parsed)
        #expect(message.path == "/coach")
        #expect(message.authorization == "Bearer sample")
        #expect(message.body == Data("{}".utf8))
    }

    @Test("AC-1 ambiguous authentication and body framing are rejected", arguments: [
        "Authorization: Bearer x\r\nAUTHORIZATION: Bearer y",
        "Transfer-Encoding: chunked\r\nContent-Length: 0",
        "Content-Length: 2048",
    ])
    func ambiguousFrames(headers: String) {
        #expect(throws: (any Error).self) {
            try MacBridgeHTTPMessage.parse(Data("POST /pair HTTP/1.1\r\n\(headers)\r\n\r\n".utf8))
        }
    }

    @Test("AC-3 error responses contain only static headers and an empty body")
    func emptyErrorResponse() throws {
        let data = MacBridgeHTTPMessage.response(statusCode: 401)
        let response = try #require(String(bytes: data, encoding: .utf8))
        #expect(response.hasPrefix("HTTP/1.1 401 "))
        #expect(response.hasSuffix("Content-Length: 0\r\n\r\n"))
    }
}
