import Foundation

struct ReleaseInformation {
    static let current = ReleaseInformation(bundle: .main)

    let versionNumber: String
    let buildNumber: String
    let commit: String?
    let expirationDate: Date?

    var version: String { "\(versionNumber) (\(buildNumber))" }
    var commitDisplayValue: String { commit ?? "Development build" }

    init(versionNumber: String, buildNumber: String, releaseCommit: String?, expirationDate: Date?) {
        self.versionNumber = versionNumber
        self.buildNumber = buildNumber
        self.expirationDate = expirationDate

        let hexDigits = "0123456789abcdef"
        let commitPrefix = releaseCommit?.prefix(7)
        commit = commitPrefix.flatMap { prefix in
            guard prefix.count == 7, prefix.lowercased().allSatisfy({ hexDigits.contains($0) }) else { return nil }
            return String(prefix)
        }
    }

    init(bundle: Bundle) {
        let profile = bundle.url(forResource: "embedded", withExtension: "mobileprovision")
            .flatMap { try? Data(contentsOf: $0) }
        self.init(
            versionNumber: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?",
            buildNumber: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?",
            releaseCommit: bundle.object(forInfoDictionaryKey: "AnimenzReleaseCommit") as? String,
            expirationDate: profile.flatMap(Self.expirationDate(in:))
        )
    }

    static func expirationDate(in profile: Data) -> Date? {
        // The app reads its own bundled profile for display. The OS enforces the signature and expiry.
        // A provisioning profile carries its property list as CMS SignedData's encapsulated content.
        let signedDataOID = Data([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x02])
        let dataOID = Data([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07, 0x01])
        var envelope = DERReader(profile)
        guard var contentInfo = envelope.readContainer(.sequence),
            contentInfo.read(.objectIdentifier) == signedDataOID,
            var signedDataWrapper = contentInfo.readContainer(.explicitContent),
            var signedData = signedDataWrapper.readContainer(.sequence),
            signedData.read(.integer) != nil,
            signedData.read(.set) != nil,
            var encapsulated = signedData.readContainer(.sequence),
            encapsulated.read(.objectIdentifier) == dataOID,
            var payload = encapsulated.readContainer(.explicitContent),
            let plistData = payload.read(.octetString),
            let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any]
        else { return nil }

        return plist["ExpirationDate"] as? Date
    }
}

/// Reads the definite-length DER elements used by an Apple provisioning profile.
private struct DERReader {
    enum Tag: UInt8 {
        case integer = 0x02
        case octetString = 0x04
        case objectIdentifier = 0x06
        case sequence = 0x30
        case set = 0x31
        case explicitContent = 0xa0
    }

    private let data: Data
    private var offset: Int

    init(_ data: Data) {
        self.data = data
        offset = data.startIndex
    }

    mutating func readContainer(_ tag: Tag) -> DERReader? {
        read(tag).map(DERReader.init)
    }

    mutating func read(_ tag: Tag) -> Data? {
        guard data.endIndex - offset >= 2, data[offset] == tag.rawValue else { return nil }
        let firstLengthOctet = data[offset + 1]
        offset += 2

        var length = Int(firstLengthOctet)
        if firstLengthOctet >= 0x80 {
            let lengthOctets = Int(firstLengthOctet & 0x7f)
            guard (1..<MemoryLayout<Int>.size).contains(lengthOctets), data.endIndex - offset >= lengthOctets
            else { return nil }
            length = 0
            for octet in data[offset..<(offset + lengthOctets)] {
                length = (length << 8) | Int(octet)
            }
            offset += lengthOctets
        }

        guard length <= data.endIndex - offset else { return nil }
        let start = offset
        offset += length
        return data[start..<offset]
    }
}
