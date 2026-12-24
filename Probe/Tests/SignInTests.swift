import Foundation
import SoulbeetCore
import Testing

@testable import SoulbeetProbe

struct SignInTests {
    @Test(arguments: [
        (" music.example.com/ ", "https://music.example.com"),
        ("https://example.com/music/", "https://example.com/music"),
        ("HTTP://192.168.1.5:9765", "http://192.168.1.5:9765"),
    ])
    func cleansTypedAddresses(typed: String, expected: String) throws {
        #expect(try SignIn.normalize(typed).absoluteString == expected)
    }

    @Test(arguments: ["", "https://", "ftp://example.com"])
    func refusesUnusableAddresses(typed: String) {
        #expect(throws: SignInError.badAddress) { try SignIn.normalize(typed) }
    }

    @Test func readsTheSessionCookie() throws {
        let token = try SignIn.token(
            from: response(cookie: "auth_token=abc.def; Path=/; HttpOnly"),
            body: Data(#"{"password_change_required":false}"#.utf8))
        #expect(token == "abc.def")
    }

    @Test func refusesTheDefaultPassword() {
        #expect(throws: SignInError.mustChangePassword) {
            try SignIn.token(
                from: response(cookie: "auth_token=abc"),
                body: Data(#"{"password_change_required":true}"#.utf8))
        }
    }

    @Test func reportsAMissingCookie() {
        #expect(throws: SignInError.noSession) {
            try SignIn.token(from: response(cookie: nil), body: Data("{}".utf8))
        }
    }

    /// Another login page in front of the server answers 200 with a web page.
    @Test func reportsAWebPageInsteadOfASession() {
        #expect(throws: SignInError.noSession) {
            try SignIn.token(from: response(cookie: "other=1"), body: Data("<html>".utf8))
        }
    }

    @Test func reportsAWrongPassword() {
        #expect(throws: SignInError.wrongPassword) {
            try SignIn.token(from: response(status: 401, cookie: nil), body: Data())
        }
        #expect(throws: SignInError.server(502)) {
            try SignIn.token(from: response(status: 502, cookie: nil), body: Data())
        }
    }

    @Test func needsALinkedMusicServer() {
        #expect(throws: SignInError.noMusicServer) { try CoreSession.musicServer(from: nil) }
    }

    /// The core's own messages can hold a stream address, which contains credentials.
    @Test func errorTextHoldsNoAddress() {
        let secret = "error for url (https://music.example.com/rest/stream?t=secret)"
        for error: FfiError in [.Http(detail: secret), .ServerHttp(status: 500, body: secret), .Io(detail: secret)] {
            let text = plainText(error)
            #expect(!text.isEmpty && !text.contains("secret") && !text.contains("example.com"))
        }
        #expect(plainText(FfiError.ServerHttp(status: 500, body: secret)).contains("500"))
    }

    @Test func saysWhenTheServerCannotBeReached() {
        let text = plainText(URLError(.cannotConnectToHost))
        #expect(text == "The server could not be reached (error -1004). Check the address and the connection.")
    }

    @Test func remembersTheSession() throws {
        let store = SessionStore(service: "SignInTests-\(UUID().uuidString)")
        defer { try? store.clear() }
        #expect(try store.load() == nil)
        for token in ["first", "second"] {
            let session = Session(server: try #require(URL(string: "https://example.com/music")), token: token)
            try store.save(session)
            #expect(try store.load() == session)
        }
        try store.clear()
        #expect(try store.load() == nil)
    }

    private func response(status: Int = 200, cookie: String?) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://example.com/api/auth/login")!, statusCode: status,
            httpVersion: nil, headerFields: cookie.map { ["Set-Cookie": $0] })!
    }
}
