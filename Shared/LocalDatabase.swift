import Foundation
import SQLite3

/// A small wrapper of SQLite. The app and the widget open the same file in the App Group, WAL lets one of them read
/// while the other writes, and a write waits for the other's one to finish.
nonisolated final class LocalDatabase: @unchecked Sendable {
    enum Value: Equatable, Sendable {
        case null
        case integer(Int64)
        case real(Double)
        case text(String)
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    typealias Row = [String: Value]

    private let connection: OpaquePointer
    // One statement at a time in this process, a transaction is not shared between threads
    private let lock = NSRecursiveLock()

    /// In memory if the URL is nil, for the tests
    init(url: URL?) throws {
        var connection: OpaquePointer?
        let path = url?.path(percentEncoded: false) ?? ":memory:"
        guard sqlite3_open_v2(path, &connection, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let connection else {
            sqlite3_close(connection)
            throw Failure(message: "Could not open the database at \(path)")
        }
        self.connection = connection
        sqlite3_busy_timeout(connection, 5000)
        if url != nil { try execute("PRAGMA journal_mode = WAL") }
    }

    deinit { sqlite3_close(connection) }

    var userVersion: Int {
        get { (try? query("PRAGMA user_version").first?["user_version"]?.integer).flatMap { $0 }.map(Int.init) ?? 0 }
        set { try? execute("PRAGMA user_version = \(newValue)") }
    }

    /// Takes the write lock at once, so a read in the transaction sees what the write is based on
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try lock.withLock {
            try execute("BEGIN IMMEDIATE")
            do {
                let result = try body()
                try execute("COMMIT")
                return result
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        }
    }

    func execute(_ sql: String, _ arguments: [Value] = []) throws {
        _ = try run(sql, arguments)
    }

    func query(_ sql: String, _ arguments: [Value] = []) throws -> [Row] {
        try run(sql, arguments)
    }

    private func run(_ sql: String, _ arguments: [Value]) throws -> [Row] {
        try lock.withLock {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
            defer { sqlite3_finalize(statement) }
            for (index, argument) in arguments.enumerated() {
                let position = Int32(index + 1)
                switch argument {
                case .null: sqlite3_bind_null(statement, position)
                case .integer(let value): sqlite3_bind_int64(statement, position, value)
                case .real(let value): sqlite3_bind_double(statement, position, value)
                case .text(let value): sqlite3_bind_text(statement, position, value, -1, Self.transient)
                }
            }
            var rows: [Row] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW: rows.append(row(of: statement))
                case SQLITE_DONE: return rows
                default: throw failure()
                }
            }
        }
    }

    private func row(of statement: OpaquePointer?) -> Row {
        var row: Row = [:]
        for column in 0..<sqlite3_column_count(statement) {
            let name = String(cString: sqlite3_column_name(statement, column))
            row[name] = switch sqlite3_column_type(statement, column) {
            case SQLITE_INTEGER: .integer(sqlite3_column_int64(statement, column))
            case SQLITE_FLOAT: .real(sqlite3_column_double(statement, column))
            case SQLITE_TEXT: .text(String(cString: sqlite3_column_text(statement, column)))
            default: .null
            }
        }
        return row
    }

    private func failure() -> Failure { Failure(message: String(cString: sqlite3_errmsg(connection))) }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}

nonisolated extension LocalDatabase.Value {
    var integer: Int64? { if case .integer(let value) = self { value } else { nil } }
    var real: Double? {
        switch self {
        case .real(let value): value
        case .integer(let value): Double(value)
        default: nil
        }
    }
    var text: String? { if case .text(let value) = self { value } else { nil } }

    init(_ value: String?) { self = value.map(Self.text) ?? .null }
    init(_ value: Int?) { self = value.map { .integer(Int64($0)) } ?? .null }
    init(_ value: Date?) { self = value.map { .real($0.timeIntervalSince1970) } ?? .null }
    init(_ value: Bool) { self = .integer(value ? 1 : 0) }
}
