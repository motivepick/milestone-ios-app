import Foundation

/// Sends the changes made on the device, then takes the changes of the back end, the device's own included. The app and
/// the widget may sync at the same time: a command sent twice is applied once, and taking the same changes twice is harmless.
nonisolated struct SyncEngine: Sendable {
    let api: APIClient
    let tasks: LocalTasks

    func sync() async throws {
        let generation = tasks.generation
        try await push()
        try tasks.apply(try await api.changes(since: tasks.seq), pulledIn: generation)
    }

    func push() async throws {
        let generation = tasks.generation
        while true {
            let commands = try tasks.pending()
            guard !commands.isEmpty, tasks.generation == generation else { return }
            let result = try await api.push(commands)
            // A rejected command is dropped too: it will never be accepted, and the pull brings the task as the back end has it
            try tasks.removeSent(result.results.map(\.commandId))
            if result.results.isEmpty { return }
        }
    }

    /// The tasks on the device are of the logged in user, those of another one are forgotten. The tasks of no one yet
    /// are kept: they were made offline after logging in, the device forgets everything on logging out.
    func checkAccount() async throws -> User {
        let user = try await api.user()
        if let known = tasks.accountId, known != user.accountId { try tasks.wipe() }
        tasks.accountId = user.accountId
        return user
    }
}
