import Foundation
import Security

/// Where your email service is, and the key that lets this app use it.
struct MailConnection: Codable, Equatable, Sendable {
    var url: URL
    var key: String

    /// Reads the code the setup script copies: "https://receipt-mail.you.workers.dev#key".
    init?(code: String) {
        let parts = code.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "#", maxSplits: 1)
        guard parts.count == 2, parts[1].count >= 20,
              let url = URL(string: String(parts[0])), let host = url.host(), !host.isEmpty,
              // Names and addresses must never travel unencrypted. localhost is for testing.
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
        else { return nil }
        self.url = url
        key = String(parts[1])
    }
}

/// Keeps the connection between launches.
@MainActor
struct MailConnectionStore {
    var load: () -> MailConnection?
    /// Nil removes it.
    var save: (MailConnection?) throws -> Void

    /// The iPhone's Keychain: the key isn't in backups or exports.
    static var keychain: MailConnectionStore {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "\(Bundle.main.bundleIdentifier ?? "receipt").mail",
            kSecAttrAccount as String: "connection",
        ]
        return MailConnectionStore {
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query.merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &result)
            guard status == errSecSuccess, let data = result as? Data else { return nil }
            return try? JSONDecoder().decode(MailConnection.self, from: data)
        } save: { connection in
            SecItemDelete(query as CFDictionary)
            guard let connection else { return }
            let status = SecItemAdd(query.merging([
                kSecValueData as String: try JSONEncoder().encode(connection),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]) { $1 } as CFDictionary, nil)
            guard status == errSecSuccess else { throw MailError.notSaved }
        }
    }

    /// Forgotten when the app closes, for tests and previews.
    static func inMemory(_ connection: MailConnection? = nil) -> MailConnectionStore {
        final class Box { var value: MailConnection?; init(_ value: MailConnection?) { self.value = value } }
        let box = Box(connection)
        return MailConnectionStore { box.value } save: { box.value = $0 }
    }
}

enum MailError: LocalizedError, Equatable {
    case badCode, badEmail, notSaved, wrongKey, offline, notSent, server, outdated
    case yourName
    case noEmail(name: String)
    case stopped(name: String)

    var errorDescription: String? {
        switch self {
        case .badCode: String(localized: "That isn't a connection code. It starts with https:// and is copied by the setup script.")
        case .badEmail: String(localized: "That doesn't look like an email address.")
        case .notSaved: String(localized: "The connection couldn't be saved on this iPhone.")
        case .wrongKey: String(localized: "The email service didn't accept this app's key. Connect it again in Settings.")
        case .offline: String(localized: "Couldn't reach the email service. Check your connection and try again.")
        case .notSent: String(localized: "The email couldn't be sent, so nothing was asked. Try again later.")
        case .server: String(localized: "The email service had a problem. Try again later.")
        case .outdated: String(localized: "Your email service needs an update before it can make links. See server/README.md, Updating.")
        case .yourName: String(localized: "Add your name in Settings first, so friends know who's asking.")
        case .noEmail(let name): String(localized: "Add an email address for \(name) first.")
        case .stopped(let name): String(localized: "\(name) has stopped emails from Receipt.")
        }
    }
}

enum EmailAddress {
    /// Trimmed and lowercased. Nil when empty; throws when it can't be an address.
    static func cleaned(_ text: String) throws -> String? {
        let email = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if email.isEmpty { return nil }
        // The same rule as server/src/validate.ts.
        let part = #"[^\s@<>"',;:()\[\]\\]+"#
        guard email.count <= 254,
              email.range(of: #"^\#(part)@\#(part)\.[^\s@<>"',;:()\[\]\\.]{2,}$"#, options: .regularExpression) != nil
        else { throw MailError.badEmail }
        return email
    }
}
