import CommonCrypto
import Foundation

/// What is kept of the password of the private collection: enough to know it again, not to read it.
struct PrivatePassword: Codable, Equatable, Sendable {
    static let shortest = 4
    /// Slow on purpose: whoever has the hash cannot try many passwords.
    static let usualRounds = 600_000
    private static let saltLength = 16, hashLength = 32

    let salt: Data, rounds: Int, hash: Data

    /// Nil only when the system gives no random bytes, or cannot make the hash.
    static func make(_ typed: String, rounds: Int = usualRounds) -> PrivatePassword? {
        var salt = Data(count: saltLength)
        let status = salt.withUnsafeMutableBytes { bytes in
            bytes.baseAddress.map { SecRandomCopyBytes(kSecRandomDefault, bytes.count, $0) } ?? errSecParam
        }
        guard status == errSecSuccess, let hash = derive(typed, salt: salt, rounds: rounds) else { return nil }
        return PrivatePassword(salt: salt, rounds: rounds, hash: hash)
    }

    func matches(_ typed: String) -> Bool {
        guard let other = Self.derive(typed, salt: salt, rounds: rounds), other.count == hash.count else { return false }
        return zip(other, hash).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private static func derive(_ typed: String, salt: Data, rounds: Int) -> Data? {
        // An accent is one letter or two, as the keyboard makes it.
        let password = Array(typed.precomposedStringWithCanonicalMapping.utf8CString.dropLast())
        guard !password.isEmpty, !salt.isEmpty, let rounds = UInt32(exactly: rounds), rounds > 0 else { return nil }
        var hash = [UInt8](repeating: 0, count: hashLength)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.count, Array(salt), salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &hash, hash.count)
        return status == kCCSuccess ? Data(hash) : nil
    }
}
