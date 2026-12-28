import Combine
import Foundation
import LeeoKit
import StoreKit
import SwiftUI

/// 앱의 계약. 켜는 것은 앱 시작의 `LeeoKit.bootstrap` 한 줄(→ EgingLabApp): 실행 횟수 · 크래시 진단 · 사용 기록.
///
/// 낚시는 전부 무료다. 값을 받는 것은 오래 하는 사람이 더 원하는 것뿐이다 — 무엇이 어느 칸인지는 `Plan` 에 있다.
enum ParkTaegongSpec: LeeoAppSpec {
    static let appName = "박태공"
    static let developerEmail = "leeo@kakao.com"
    static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.Ysoup.FeedbackHub",
                                             appIdentifier: "com.leeo.EgingLab")
    static let legal = LeeoLegalConfig(
        privacyURL: URL(string: "https://m1zz.github.io/ParkTaegong/privacy.html")!,
        supportURL: URL(string: "https://m1zz.github.io/ParkTaegong/support.html")!,
        marketingURL: URL(string: "https://m1zz.github.io/ParkTaegong/")!)
    static var appStoreID: String? { "6846425814" }

    static let monetization = LeeoMonetization.freemiumSubscription(
        LeeoSubscriptionConfig(
            productIDs: Plan.productIDs,
            // 자체 약관이 없으므로 애플 표준 사용권 계약(EULA)을 건다. 구독을 파는 앱의 심사 필수 항목이다.
            termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!,
            // 잠그는 자리는 `Plans` 가 본다 — 아래 게이트는 그 자리를 적어 둔 계약이다.
            gate: LeeoGatePolicy(
                freeLimits: [Plan.Feature.rigs.rawValue: Plan.rigRoom(.free)],
                tiers: [
                    LeeoTier(id: "plus", name: "Plus", productIDs: [Plan.plusYearly, Plan.plusLifetime],
                             features: [Plan.Feature.rigs.rawValue]),
                    LeeoTier(id: "pro", name: "Pro", productIDs: [Plan.proYearly, Plan.proLifetime],
                             features: [Plan.Feature.sync.rawValue]),
                ]),
            // 개발자 응원하기(팁) — 소모성 셋. 기능을 열지 않는다.
            tipJar: LeeoTipJarConfig(productIDs: Plan.tips)))

    /// 익명 사용 기록 — 하루 한 번 연 날 · 핵심 행동 · 요금제 화면 흐름을 피드백 허브로.
    static let analytics: any LeeoAnalytics = LeeoUsageAnalytics(spec: ParkTaegongSpec.self)

    static var dataPromise: LeeoDataPromise {
        LeeoDataPromise(onDevice: [String(localized: "조과 기록 · 장비 · 게임 속 돈 · 설정")],
                        inICloud: [String(localized: "조과 기록 · 장비 · 게임 속 돈 (Pro 동기화를 쓸 때)")], worksOffline: true)
    }

    /// 앞으로 만들 것. 설정 ▸ 앞으로 만들 기능이 이 목록을 보여 준다.
    static var roadmap: [LeeoRoadmapItem] {[
        LeeoRoadmapItem(id: "sync", status: .shipped("2026.51.1"),
                        title: String(localized: "기기 사이 동기화"),
                        detail: String(localized: "조과 기록과 장비를 다른 기기에서 그대로 이어 가요 (Pro)")),
        LeeoRoadmapItem(id: "paint", status: .planned,
                        title: String(localized: "에기 직접 칠하기"),
                        detail: String(localized: "색과 무늬를 골라 나만의 에기를 만들어 써요 (Plus)")),
        LeeoRoadmapItem(id: "waters", status: .planned,
                        title: String(localized: "새 바다와 새 어종"),
                        detail: String(localized: "새 출조지와 거기 사는 어종을 더해요 (Pro)")),
    ]}
}

/// 어느 칸(무료 · Plus · Pro)이 무엇을 여는가.
///
///  · 무료: 낚시 전부 — 열여섯 어종, 모든 출조지, 상점과 장비, 도감 · 수첩, 이달의 박태공, 채비 보관함 5칸
///  · Plus: 채비 보관함 15칸
///  · Pro:  Plus 전부 + 채비 보관함 무제한 + 기기 사이 동기화 (`CloudSave`)
///
/// ⚠️ 이미 담아 둔 채비는 칸이 내려가도 그대로 쓰고 지울 수 있다. 한도는 **새로 담을 때만** 본다.
enum Plan {
    enum Tier: Int, Comparable, CaseIterable {
        case free, plus, pro
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

        var name: String {
            switch self {
            case .free: LeeoSettingsText.free
            case .plus: "Plus"
            case .pro: "Pro"
            }
        }
    }

    /// 값을 받고 여는 것.
    enum Feature: String, Identifiable {
        case rigs, sync
        var id: String { rawValue }
    }

    /// 채비 보관함에 담을 수 있는 수.
    static func rigRoom(_ tier: Tier) -> Int {
        switch tier {
        case .free: 5
        case .plus: 15
        case .pro: .max
        }
    }

    // ⚠️ App Store Connect 의 상품과 글자 하나까지 같아야 한다. 연 구독 둘은 한 구독 그룹에, Pro 가 위 단계다.
    private static let base = "com.leeo.EgingLab"
    static let plusYearly = base + ".plus.yearly"
    static let plusLifetime = base + ".plus.lifetime"
    static let proYearly = base + ".pro.yearly"
    static let proLifetime = base + ".pro.lifetime"
    /// 개발자 응원 팁. 아무것도 열지 않는다 — `productIDs` 에 넣지 않는다.
    static let tips = ["small", "medium", "large"].map { base + ".tip." + $0 }

    static let productIDs = [plusYearly, plusLifetime, proYearly, proLifetime]
    static let subscriptions: Set<String> = [plusYearly, proYearly]
    private static let tierByProduct: [String: Tier] = [
        plusYearly: .plus, plusLifetime: .plus, proYearly: .pro, proLifetime: .pro,
    ]

    /// 가진 상품들이 여는 칸. 가장 높은 것.
    static func tier(owning products: Set<String>) -> Tier {
        products.compactMap { tierByProduct[$0] }.max() ?? .free
    }

    static func product(_ tier: Tier, _ term: LeeoPlanTerm) -> String {
        switch (tier, term) {
        case (.plus, .yearly): plusYearly
        case (.plus, .lifetime): plusLifetime
        case (_, .yearly): proYearly
        case (_, .lifetime): proLifetime
        }
    }
}

/// 요금제를 파는 자리. 속은 전부 `LeeoStore` 다 — 상품 · 구매 · 복원 · 거래 리스너 · 팁이 그 안에 있다.
/// 여기서는 그 값을 칸(`Plan.Tier`)으로 바꿔 기억하기만 한다.
@MainActor
@Observable
final class Plans {
    static let shared = Plans()

    @ObservationIgnored let store: LeeoStore
    /// 지금 쓰는 칸. 마지막으로 확인한 것을 기억해 두어, 켜자마자 무료로 내려앉지 않는다.
    private(set) var tier = Tier.remembered
    private(set) var products: [Product] = []
    /// 지금 살아 있는 구독. 있으면 회원 카드에 구독 관리가 선다.
    private(set) var subscription: LeeoGraduation.Subscription?
    var isWorking: Bool { store.purchasingProductID != nil || store.isRestoring }

    typealias Tier = Plan.Tier
    /// ⚠️ 이번 실행에서 영수증을 실제로 읽기 전에는 칸을 적지 않는다. 불러오는 중의 빈 권한을 적으면 산 사람이 무료로 못박힌다.
    @ObservationIgnored private var checked = false
    @ObservationIgnored private var watching: AnyCancellable?

    private init() {
        guard let config = ParkTaegongSpec.paywall else { preconditionFailure("계약에 요금제가 없다") }
        store = LeeoStore(config: config)
        // objectWillChange 는 바뀌기 직전에 온다. 다음 차례로 미뤄 읽는다.
        watching = store.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.pull() }
        }
    }

    var tipJar: LeeoTipJar {
        guard let tipJar = store.tipJar else { preconditionFailure("계약에 팁이 없다") }
        return tipJar
    }

    /// 채비를 하나 더 담을 수 있는가.
    func hasRoom(forRigs count: Int) -> Bool { count < Plan.rigRoom(tier) }

    func product(_ id: String) -> Product? { products.first { $0.id == id } }

    /// 영수증을 다시 읽어 칸을 정한다. 앱이 켜질 때와 앞으로 나올 때마다.
    func refresh() async {
        await store.refreshEntitlements()
        checked = true
        await store.loadProducts()
        subscription = await LeeoGraduation.currentSubscription(among: Plan.subscriptions)
        pull()
    }

    /// ⚠️ `action` 은 화면의 `@Environment(\.purchase)` 다. 결제 시트가 그 화면의 창에 뜨게.
    func buy(_ product: Product, using action: PurchaseAction) async -> Bool {
        let bought = await store.purchase(product) { try await action($0) }
        checked = true
        subscription = await LeeoGraduation.currentSubscription(among: Plan.subscriptions)
        pull()
        return bought
    }

    /// 되찾은 것이 있으면 true.
    func restore() async -> Bool {
        await store.restore()
        checked = true
        pull()
        return tier > .free
    }

    private func pull() {
        products = store.products
        guard checked else { return }
        tier = Plan.tier(owning: store.purchasedProductIDs)
        UserDefaults.standard.set(tier.rawValue, forKey: Tier.key)
    }
}

extension Plan.Tier {
    fileprivate static let key = "plan.tier"
    fileprivate static var remembered: Self { Self(rawValue: UserDefaults.standard.integer(forKey: key)) ?? .free }
}

#if DEBUG
extension ParkTaegongSpec {
    /// 계약 점검에서 배포를 막는 것들. 비어 있어야 낼 수 있다 (→ PlanTests).
    @MainActor static var blockers: [String] {
        LeeoPreflight.runtimeAudit(self).filter { $0.severity == .error }.map { "\($0.code): \($0.message)" }
    }
}
#endif
