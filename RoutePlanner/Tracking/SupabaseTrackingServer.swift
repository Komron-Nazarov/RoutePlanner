//
//  SupabaseTrackingServer.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore
import Supabase

/// The only file that knows about Supabase.
final class SupabaseTrackingServer: TrackingServer {
    private let client: SupabaseClient
    private let signIn = SignIn()

    init(keys: TrackingKeys) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        client = SupabaseClient(
            supabaseURL: keys.url, supabaseKey: keys.key,
            options: SupabaseClientOptions(
                auth: .init(emitLocalSessionAsInitialSession: true),
                global: .init(session: URLSession(configuration: configuration))
            )
        )
    }

    // MARK: Seller

    func publish(_ updates: [TrackingUpdate]) async throws {
        try await translated {
            try await signIn.run(client)
            _ = try await client.from("tracking_orders").upsert(updates, onConflict: "id", returning: .minimal).execute()
        }
    }

    func remove(_ ids: [UUID]) async throws {
        guard client.auth.currentSession != nil else { return }
        try await translated {
            _ = try await client.from("tracking_orders").delete(returning: .minimal).in("id", values: ids).execute()
        }
    }

    func removeEverything() async throws {
        guard let owner = client.auth.currentSession?.user.id else { return }
        try await translated {
            _ = try await client.from("tracking_orders").delete(returning: .minimal).eq("owner", value: owner).execute()
        }
        // The next order starts under a new nameless account.
        try? await client.auth.signOut(scope: .local)
    }

    func report(_ position: Coordinate) async throws {
        guard client.auth.currentSession != nil else { return }
        try await translated {
            _ = try await client.rpc("report_position", params: ["lat": position.latitude, "lon": position.longitude]).execute()
        }
    }

    // MARK: Client

    func tracking(_ code: TrackingCode) async throws -> TrackingSnapshot {
        let data = try await translated { try await client.rpc("get_tracking", params: ["code": code.text]).execute().data }
        guard let reply = try? JSONDecoder().decode(TrackingReply.self, from: data) else { throw TrackingError.unavailable }
        return try reply.result.get()
    }

    func changes(_ code: TrackingCode) async -> AsyncStream<Void> {
        let client = client
        let channel = client.channel("track:\(code.text)")
        let signals = channel.broadcastStream(event: "changed")
        let statuses = channel.statusChange
        return AsyncStream { continuation in
            let task = Task {
                do {
                    try await channel.subscribeWithError()
                    // Something could change while the connection was being made.
                    continuation.yield()
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        group.addTask { for await _ in signals { continuation.yield() } }
                        group.addTask { for await status in statuses where status == .subscribed { continuation.yield() } }
                        try await group.waitForAll()
                    }
                } catch {}
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                Task { await client.removeChannel(channel) }
            }
        }
    }

    // MARK: Errors

    private func translated<Value: Sendable>(_ work: () async throws -> Value) async throws -> Value {
        do {
            return try await work()
        } catch let error as TrackingError {
            throw error
        } catch is URLError {
            throw TrackingError.offline
        } catch let error as PostgrestError {
            switch error.code ?? "" {
            case "PGRST202", "PGRST205", "42P01", "42883": throw TrackingError.tablesAreMissing
            case "42501", "PGRST204": throw TrackingError.rejected
            case let code where code.hasPrefix("22") || code.hasPrefix("23"): throw TrackingError.rejected
            default: throw TrackingError.unavailable
            }
        } catch let error as AuthError where error.errorCode == .anonymousProviderDisabled {
            throw TrackingError.anonymousSignInIsOff
        } catch {
            throw (error as NSError).domain == NSURLErrorDomain ? TrackingError.offline : TrackingError.unavailable
        }
    }

    /// One account for this phone. A saved session is never replaced only because the network is down.
    private actor SignIn {
        private var running: Task<Void, Error>?
        private var failedAt = Date.distantPast

        func run(_ client: SupabaseClient) async throws {
            if client.auth.currentSession != nil { return }
            if let running { return try await running.value }
            // One account a minute at most, if the keychain does not keep it.
            guard Date.now.timeIntervalSince(failedAt) > 60 else { throw TrackingError.unavailable }
            let task = Task {
                _ = try await client.auth.signInAnonymously()
                // Without a saved session the next request would go out as a stranger and be refused for good.
                guard client.auth.currentSession == nil else { return }
                failedAt = .now
                throw TrackingError.unavailable
            }
            running = task
            defer { running = nil }
            try await task.value
        }
    }
}
