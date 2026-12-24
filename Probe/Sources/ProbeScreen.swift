import SwiftUI
import SoulbeetCore

@MainActor @Observable
final class ProbeModel {
    let log = ProbeLog()
    private(set) var session: CoreSession?
    private(set) var isBusy = false
    private(set) var message: String?
    private(set) var songs: [FfiTrack] = []
    var selectedSong: String?
    private let store = SessionStore()

    func start() async {
        guard session == nil, !isBusy else { return }
        await run("Start") {
            guard let saved = try store.load() else { return }
            session = try await CoreSession.open(saved, log: log)
            try await loadSongs()
        }
    }

    func signIn(address: String, username: String, password: String) async {
        await run("Sign-in") {
            let server = try SignIn.normalize(address)
            let token = try await SignIn.login(
                server: server, username: username.trimmingCharacters(in: .whitespaces), password: password)
            let saved = Session(server: server, token: token)
            let opened = try await CoreSession.open(saved, log: log)
            if let error = opened.connectionError {
                await opened.close()
                throw error
            }
            try store.save(saved)
            session = opened
            log.pass("Sign-in")
        }
    }

    func sync() async {
        await run("Sync") {
            guard let session else { return }
            let report = try await session.sync()
            let stats = try await session.core.libraryStats()
            log.note(
                "Library: \(stats.albumCount) albums, \(stats.trackCount) songs, "
                    + "\(stats.playlistCount) playlists. Warnings: \(report.warnings.count).")
            log.pass("Sync")
            try await loadSongs()
        }
    }

    func download() async {
        await run("Download") {
            guard let session, let selectedSong else { return }
            try await session.download(selectedSong, log: log)
            log.pass("Download")
        }
    }

    func check(_ name: String, _ work: (ProbePlayer, [FfiTrack]) async throws -> Void) async {
        await run(name) {
            guard let session else { return }
            try await work(ProbePlayer(session: session, log: log), songs)
        }
    }

    private func loadSongs() async throws {
        songs = try await session?.songs() ?? []
        if !songs.contains(where: { $0.id == selectedSong }) { selectedSong = songs.first?.id }
    }

    private func run(_ check: String, _ work: () async throws -> Void) async {
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch {
            message = plainText(error)
            log.fail(check, plainText(error))
        }
    }
}

struct ProbeScreen: View {
    @State private var model = ProbeModel()
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                if model.session == nil { signIn } else { checks }
                if let message = model.message {
                    Section { Text(message).foregroundStyle(.red) }
                }
                Section("Log") {
                    ForEach(Array(model.log.lines.suffix(30).reversed().enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced())
                    }
                    Button("Copy report") { UIPasteboard.general.string = model.log.report }
                }
            }
            .navigationTitle("Soulbeet Probe")
            .overlay { if model.isBusy { ProgressView().controlSize(.large) } }
        }
        .task { await model.start() }
    }

    private var signIn: some View {
        Section("Test account") {
            TextField("Server address", text: $address)
                .keyboardType(.URL)
                .textContentType(.URL)
            TextField("Username", text: $username)
                .textContentType(.username)
            SecureField("Password", text: $password)
                .textContentType(.password)
            Button("Sign in") {
                Task {
                    await model.signIn(address: address, username: username, password: password)
                    password = ""
                }
            }
            .disabled(model.isBusy || address.isEmpty || username.isEmpty || password.isEmpty)
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }

    private var checks: some View {
        Section("Checks") {
            Button("Sync") { Task { await model.sync() } }
            if !model.songs.isEmpty {
                Picker("Song", selection: $model.selectedSong) {
                    ForEach(model.songs, id: \.id) { song in
                        Text("\(song.title) (\(song.suffix ?? "?"))").tag(Optional(song.id))
                    }
                }
                Button("Download") { Task { await model.download() } }
                Button("Play the download offline") {
                    Task { await model.check("Offline download") { player, _ in try await player.playDownloadOffline() } }
                }
                Button("Stream as MP3") {
                    Task { await model.check("MP3 conversion") { try await $0.streamAsMP3($1) } }
                }
                Button("Stream while locked") {
                    Task { await model.check("Stream while locked") { try await $0.streamLocked($1) } }
                }
            }
        }
        .disabled(model.isBusy)
    }
}
