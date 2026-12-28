import CryptoKit
import Foundation
import Observation

/// iCloud 의 작은 선반. 시험에서는 가짜를 끼운다.
protocol CloudShelf: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ value: Any?, forKey key: String)
}

extension NSUbiquitousKeyValueStore: CloudShelf {}

/// 낚시 기록과 살림을 iCloud 로 다른 기기에 잇는다 (Pro).
///
/// 저장 한 벌을 통째로 주고받는다. 돈 · 재고 · 조과가 서로 물려 있어, 조각을 섞으면 장부가 어긋난다.
/// 규칙은 하나다 — **나중에 낚시한 기기의 것이 이긴다.** 아직 아무것도 하지 않은 기기는 언제나 진다.
@MainActor @Observable
final class CloudSave {
    static let shared = CloudSave(local: .standard, cloud: NSUbiquitousKeyValueStore.default)

    /// 함께 다니는 것. 진동 세기 · 시점 같은 기기 설정과 요금제 기억은 넣지 않는다.
    static let keys = ["catchLog", "egiTally", "money", "bought", "stock", "health", "mends", "nicknames", "handles", "rigs",
                       "worn", "tunes", "leavesPaid", "badgesTold", "rocksOpen", "bookedTrip", "bookedFor",
                       "hasWound", "hasPumped", "hasLoosed", "hasSnapped", "sawClass"]
    /// iCloud 선반 한 칸에 들어가는 크기 (1MB 에서 여유를 둔다).
    static let room = 900_000

    /// 다른 기기의 저장을 받아들일 때마다 오른다. 화면이 이것을 보고 저장을 다시 읽는다.
    private(set) var generation = 0
    private(set) var lastSynced: Date?
    /// 기록이 너무 커서 올리지 못했다.
    private(set) var isFull = false

    /// 다른 기기의 저장으로 바꾸기 직전에 부른다 — 지금 것을 떠 둘 자리.
    @ObservationIgnored var beforeAdopting: () -> Void = {}
    @ObservationIgnored private let local: UserDefaults
    @ObservationIgnored private let cloud: CloudShelf
    @ObservationIgnored private let device: String

    init(local: UserDefaults, cloud: CloudShelf) {
        self.local = local
        self.cloud = cloud
        if let known = local.string(forKey: "sync.device") {
            device = known
        } else {
            device = UUID().uuidString
            local.set(device, forKey: "sync.device")
        }
    }

    private struct Save: Codable {
        var stamp: Date
        var device: String
        var body: Data      // 눌러 담은 저장 한 벌
    }

    /// 맞춘다: 다른 기기의 것이 더 새로우면 받아들이고, 이 기기의 것이 더 새로우면 올린다.
    /// 받아들였으면 true.
    @discardableResult
    func sync(isPro: Bool, now: Date = .now) -> Bool {
        guard isPro else { return false }
        let mine = Self.pack(snapshot()), digest = Self.digest(mine)
        let hasProgress = Self.keys.contains { local.object(forKey: $0) != nil }
        if hasProgress, digest != local.string(forKey: "sync.digest") {      // 지난번 맞춘 뒤로 낚시를 했다
            local.set(digest, forKey: "sync.digest")
            local.set(now.timeIntervalSince1970, forKey: "sync.stamp")
        }
        let stamp = local.object(forKey: "sync.stamp") == nil ? Date.distantPast : Date(timeIntervalSince1970: local.double(forKey: "sync.stamp"))
        let theirs = cloud.data(forKey: "save").flatMap { try? PropertyListDecoder().decode(Save.self, from: $0) }
        lastSynced = now

        if let theirs, theirs.device != device, theirs.stamp > stamp,
           let body = try? (theirs.body as NSData).decompressed(using: .zlib) as Data, Self.digest(body) != digest,
           let values = Self.unpack(body) {
            if hasProgress { beforeAdopting() }
            for key in Self.keys {
                if let value = values[key] { local.set(value, forKey: key) } else { local.removeObject(forKey: key) }
            }
            local.set(Self.digest(body), forKey: "sync.digest")
            local.set(theirs.stamp.timeIntervalSince1970, forKey: "sync.stamp")
            generation += 1
            return true
        }
        if hasProgress, stamp > (theirs?.stamp ?? .distantPast),
           let body = try? (mine as NSData).compressed(using: .zlib) as Data,
           let save = try? PropertyListEncoder().encode(Save(stamp: stamp, device: device, body: body)) {
            isFull = save.count > Self.room
            if !isFull { cloud.set(save, forKey: "save") }
        }
        return false
    }

    private func snapshot() -> [String: Any] {
        Self.keys.reduce(into: [:]) { $0[$1] = local.object(forKey: $1) }
    }

    // 같은 저장은 언제 담아도 같은 글이 되어야 한다 (바뀌었는지를 글로 견준다). 그래서 열쇠 순서를 세운 JSON 으로 담는다.
    private static let wrap = "$data"      // JSON 에 못 담는 Data 를 감싸는 이름

    private static func pack(_ values: [String: Any]) -> Data {
        let plain = values.mapValues { ($0 as? Data).map { [wrap: $0.base64EncodedString()] as Any } ?? $0 }
        return (try? JSONSerialization.data(withJSONObject: plain, options: .sortedKeys)) ?? Data()
    }

    private static func unpack(_ data: Data) -> [String: Any]? {
        guard let plain = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return plain.mapValues { value in
            guard let wrapped = value as? [String: String], wrapped.count == 1, let text = wrapped[wrap],
                  let data = Data(base64Encoded: text) else { return value }
            return data
        }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
