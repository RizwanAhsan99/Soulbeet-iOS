import Foundation
import SoulbeetCore

enum SignInError: Error, Equatable {
    case badAddress, wrongPassword, mustChangePassword, noSession, noMusicServer
    case server(Int)
}

enum SignIn {
    private struct Answer: Decodable {
        let password_change_required: Bool?
    }

    static func normalize(_ typed: String) throws -> URL {
        var address = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.contains("://") { address = "https://" + address }
        guard var parts = URLComponents(string: address),
            let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
            let host = parts.host, !host.isEmpty, parts.user == nil
        else { throw SignInError.badAddress }
        parts.scheme = scheme
        parts.query = nil
        parts.fragment = nil
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        guard let url = parts.url else { throw SignInError.badAddress }
        return url
    }

    static func login(server: URL, username: String, password: String) async throws -> String {
        var request = URLRequest(url: server.appending(path: "api/auth/login"), timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(["username": username, "password": password])

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        let (body, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw SignInError.noSession }
        return try token(from: response, body: body)
    }

    static func token(from response: HTTPURLResponse, body: Data) throws -> String {
        if response.statusCode == 401 { throw SignInError.wrongPassword }
        guard response.statusCode == 200 else { throw SignInError.server(response.statusCode) }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: body),
            let url = response.url,
            let headers = response.allHeaderFields as? [String: String]
        else { throw SignInError.noSession }
        if answer.password_change_required == true { throw SignInError.mustChangePassword }
        let cookie = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
            .first { $0.name == "auth_token" && !$0.value.isEmpty }
        guard let cookie else { throw SignInError.noSession }
        return cookie.value
    }
}

/// What went wrong, without the core's own text: it can hold a stream address with credentials.
func plainText(_ error: any Error) -> String {
    switch error {
    case let error as ProbeFailure:
        error.text
    case let error as SignInError:
        switch error {
        case .badAddress: "This is not a usable server address."
        case .wrongPassword: "The username or password is wrong."
        case .mustChangePassword: "Change the default password on the Soulbeet website first."
        case .noSession: "The address answered, but not like a Soulbeet server."
        case .noMusicServer: "This account has no Navidrome linked. Link it on the Soulbeet website first."
        case .server(let status): "The server answered with error \(status)."
        }
    case let error as FfiError:
        switch error {
        case .Http: "The connection to the server failed."
        case .WebSocket: "The live connection failed."
        case .Offline: "This needs a connection, or the song is not downloaded."
        case .ServerHttp(let status, _): "The server answered with error \(status)."
        case .Subsonic(let code, _): "Navidrome answered with error \(code)."
        case .Database, .Migration: "The database on the phone could not be used."
        case .Io: "A file on the phone could not be read or written."
        default: "Soulbeet's core reported \(Mirror(reflecting: error).children.first?.label ?? "an error")."
        }
    case let error as URLError:
        "The server could not be reached (error \(error.errorCode)). Check the address and the connection."
    default:
        "Error \((error as NSError).code) (\((error as NSError).domain))."
    }
}
