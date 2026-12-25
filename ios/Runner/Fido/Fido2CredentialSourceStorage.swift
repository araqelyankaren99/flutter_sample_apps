import Foundation
import CSQLite
import WebAuthn

enum SqlLiteError: Error {
    case openFailed
    case storeFailed
    case loadFailed
    case deleteFailed
    case prepareFailed
}

final class Fido2CredentialSourceStorage: CredentialSourceStorage {
    private var db: OpaquePointer?
    private let tablename = "WebAuthnCredentialSource"

    init?() {
        guard let documentsDir = try? FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else {
            return nil
        }
        let path = documentsDir.appendingPathComponent("fido2_credential.sqlite").path

        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
            return nil
        }
        let schema = """
                         CREATE TABLE IF NOT EXISTS \(tablename) (
                             credId TEXT PRIMARY KEY NOT NULL,
                             type TEXT NOT NULL,
                             aaguid TEXT NOT NULL,
                             userId TEXT,
                             rpId TEXT NOT NULL,
                             signatureCounter UNSIGNED INTEGER NOT NULL
                         );
                     """
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK else { return nil }
    }

    deinit {
        sqlite3_close(db)
    }

    func store(_ credSrc: PublicKeyCredentialSource) -> Result<(), Error> {
        let userIdSql = credSrc.userId.map { "'\($0)'" } ?? "NULL"
        let query = """
                        INSERT INTO \(tablename) (credId, type, aaguid, userId, rpId, signatureCounter)
                        VALUES ('\(credSrc.id)', '\(credSrc.type)', '\(credSrc.aaguid)', \(userIdSql), '\(credSrc.rpId)', 0)
                        ON CONFLICT(credId) DO UPDATE SET
                            type = excluded.type,
                            aaguid = excluded.aaguid,
                            userId = excluded.userId,
                            rpId = excluded.rpId,
                            signatureCounter = 0;
                    """
        guard sqlite3_exec(db, query, nil, nil, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.storeFailed)
        }
        return .success(())
    }

    func load(_ credId: String) -> Result<PublicKeyCredentialSource?, Error> {
        let query = "SELECT credId, type, aaguid, userId, rpId FROM \(tablename) WHERE credId = '\(credId)';"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.prepareFailed)
        }
        defer { sqlite3_finalize(stmt) }

        guard sqlite3_step(stmt) == SQLITE_ROW else { return .success(nil) }
        let src = PublicKeyCredentialSource(
            id: String(cString: sqlite3_column_text(stmt, 0)),
            type: String(cString: sqlite3_column_text(stmt, 1)),
            aaguid: String(cString: sqlite3_column_text(stmt, 2)),
            userId: sqlite3_column_text(stmt, 3).flatMap { String(cString: $0) },
            rpId: String(cString: sqlite3_column_text(stmt, 4))
        )
        return .success(src)
    }

    func loadAll() -> Result<[PublicKeyCredentialSource]?, Error> {
        let query = "SELECT credId, type, aaguid, userId, rpId FROM \(tablename);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.prepareFailed)
        }
        defer { sqlite3_finalize(stmt) }

        var out: [PublicKeyCredentialSource] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(PublicKeyCredentialSource(
                id: String(cString: sqlite3_column_text(stmt, 0)),
                type: String(cString: sqlite3_column_text(stmt, 1)),
                aaguid: String(cString: sqlite3_column_text(stmt, 2)),
                userId: sqlite3_column_text(stmt, 3).flatMap { String(cString: $0) },
                rpId: String(cString: sqlite3_column_text(stmt, 4))
            ))
        }
        return .success(out.isEmpty ? nil : out)
    }

    func delete(_ credId: String) -> Result<(), Error> {
        let query = "DELETE FROM \(tablename) WHERE credId = '\(credId)';"
        guard sqlite3_exec(db, query, nil, nil, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.deleteFailed)
        }
        return .success(())
    }

    func increaseSignatureCounter(_ credSrcId: String) -> Result<UInt32, Error> {
        let updateQuery = """
                              UPDATE \(tablename) SET signatureCounter = signatureCounter + 1
                              WHERE credId = '\(credSrcId)';
                          """
        guard sqlite3_exec(db, updateQuery, nil, nil, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.storeFailed)
        }
        let readQuery = "SELECT signatureCounter FROM \(tablename) WHERE credId = '\(credSrcId)';"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, readQuery, -1, &stmt, nil) == SQLITE_OK else {
            return .failure(SqlLiteError.prepareFailed)
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return .failure(SqlLiteError.loadFailed) }
        return .success(UInt32(sqlite3_column_int(stmt, 0)))
    }
}
