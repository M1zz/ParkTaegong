import LeeoKit
import StoreKit
import SwiftUI

/// 세 칸(무료 · Plus · Pro)을 파는 한 장 — LeeoKit `LeeoShowcasePaywall` 틀.
///
///   Plus | Pro        살 수 있는 칸. 들어온 자리의 칸이 먼저 골라져 있다
///   기능 그림          고른 칸에서 열리는 것
///   연 구독 · 평생      LeeoTermPicker
///   ═ 떠 있는 단추 ═   고른 칸 · 길을 산다
///   아래              복원 · 코드 사용 · 구독 고지 · 약관
///
/// ⚠️ 상품이 오지 않으면 그 길의 단추는 눌리지 않는다. 이미 가진 칸은 고를 수 없다.
struct PlanView: View {
    /// 어느 문턱에서 열렸는가. 설정에서 열면 nil.
    var reason: Plan.Feature?

    @State private var plans = Plans.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    @State private var chosen: Plan.Tier?
    @State private var plusTerm = LeeoPlanTerm.yearly
    @State private var proTerm = LeeoPlanTerm.yearly
    @State private var failure: String?
    @State private var nothingToRestore = false
    @State private var redeeming = false

    var body: some View {
        NavigationStack {
            LeeoShowcasePaywall(showcases: showcases, reason: reason?.rawValue ?? "settings") {
                if buyable.count > 1 { tierSwitch }
            } plans: {
                if let tier = selected {
                    LeeoTermPicker(term: term(tier),
                                   yearly: plans.product(Plan.product(tier, .yearly)),
                                   lifetime: plans.product(Plan.product(tier, .lifetime)))
                } else {
                    Text("모든 기능이 열려 있어요. 고마워요").font(.headline).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            } button: {
                if let tier = selected {
                    let product = plans.product(Plan.product(tier, term(tier).wrappedValue))
                    LeeoPrimaryButton(title: tier == .plus ? String(localized: "Plus 시작하기") : String(localized: "Pro 시작하기"),
                                      isWorking: plans.isWorking) {
                        guard let product else { return }
                        Task { await buy(product) }
                    }
                    .disabled(plans.isWorking || product == nil)
                }
            } details: {
                VStack(spacing: 20) {
                    HStack(spacing: 24) {
                        Button("구매 복원") { Task { await restore() } }.disabled(plans.isWorking)
                        // 선물 · 할인으로 받은 App Store 코드를 앱 안에서 바로 쓴다. 시트가 닫히면 권한을 다시 읽는다.
                        if plans.tier < .pro { Button(LeeoGiftText.redeemEntry) { redeeming = true } }
                    }
                    .offerCodeRedemption(isPresented: $redeeming) { _ in Task { await plans.refresh() } }
                    legal
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                        .accessibilityLabel("닫기")
                }
            }
        }
        .alert("구매를 완료하지 못했어요", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
        .alert("복원할 구매가 없어요", isPresented: $nothingToRestore) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("이 Apple 계정으로 산 기록을 찾지 못했어요. 구매할 때 쓴 계정으로 로그인했는지 확인해 주세요.")
        }
        // 요금제 화면이 열리는 순간이 "이미 샀는데 왜 또" 를 잡을 마지막 기회다.
        .task { await plans.refresh() }
        .onChange(of: plans.tier) { old, new in if new > old { dismiss() } }
    }

    // MARK: - 칸

    /// 살 수 있는 칸 — 이미 가진 칸과 그 아래는 빠진다.
    private var buyable: [Plan.Tier] { [.plus, .pro].filter { $0 > plans.tier } }

    private var selected: Plan.Tier? {
        if let chosen, buyable.contains(chosen) { return chosen }
        let wanted: Plan.Tier = reason == .sync ? .pro : .plus
        return buyable.contains(wanted) ? wanted : buyable.first
    }

    private func term(_ tier: Plan.Tier) -> Binding<LeeoPlanTerm> { tier == .plus ? $plusTerm : $proTerm }

    private var tierSwitch: some View {
        HStack(spacing: 4) {
            ForEach(buyable, id: \.self) { tier in
                let on = tier == selected
                Button { withAnimation(.snappy(duration: 0.25)) { chosen = tier } } label: {
                    Text(verbatim: tier.name)
                        .font(.body.weight(.bold))
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if on { Capsule().fill(Color(uiColor: .systemBackground)).shadow(color: .black.opacity(0.08), radius: 3, y: 1) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    // MARK: - 그림 장

    /// 고른 칸에서 열리는 것만. 다 가진 사람에게는 전부.
    private var showcases: [LeeoShowcase] {
        selected == .plus ? Plan.Tier.plus.pages : Plan.Tier.pro.pages
    }

    private var legal: some View {
        VStack(spacing: 8) {
            Text("평생은 한 번만 결제해요. 연 구독은 갱신일 24시간 전까지 해지하지 않으면 자동으로 갱신되고, App Store 계정 설정에서 관리할 수 있어요.")
                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                if let terms = ParkTaegongSpec.paywall?.termsURL { Link("이용약관 (EULA)", destination: terms) }
                Link("개인정보처리방침", destination: ParkTaegongSpec.legal.privacyURL)
            }
            .font(.body).foregroundStyle(.secondary)
        }
    }

    // MARK: - 동작

    private func buy(_ product: Product) async {
        // 결제 시트를 닫은 것은 실패가 아니다 — 오류 문장이 있을 때만 알린다.
        if await !plans.buy(product, using: purchase), let message = plans.store.lastError { failure = message }
    }

    private func restore() async {
        guard await !plans.restore() else { return }
        if let message = plans.store.lastError { failure = message } else { nothingToRestore = true }
    }
}

extension Plan.Tier {
    /// 이 칸에서 열리는 것. 요금제 화면과 회원 카드가 같은 말을 쓴다.
    fileprivate var pages: [LeeoShowcase] {
        switch self {
        case .free: []
        case .plus: [
            LeeoShowcase(id: "rigs", title: String(localized: "채비 보관함 15칸"),
                         detail: String(localized: "어종마다, 바다마다 맞춘 채비를 열다섯 개까지 담아 배에 가져가요"),
                         systemImage: "shippingbox.fill", tint: .teal),
        ]
        case .pro: [
            LeeoShowcase(id: "rigs", title: String(localized: "채비 보관함 무제한"),
                         detail: String(localized: "만든 채비를 몇 개든 담아 두고 골라 써요"),
                         systemImage: "shippingbox.fill", tint: .teal),
            LeeoShowcase(id: "sync", title: String(localized: "기기 사이 동기화"),
                         detail: String(localized: "조과 기록과 장비를 다른 기기에서 그대로 이어 가요"),
                         systemImage: "arrow.triangle.2.circlepath.icloud.fill", tint: .teal),
            LeeoShowcase(id: "future", title: String(localized: "앞으로의 Pro 기능"),
                         detail: String(localized: "새로 생기는 Pro 기능도 모두 포함돼요"), systemImage: "sparkles", tint: .teal),
        ]
        }
    }

    /// 회원 카드에 넘길 지금 요금제. 무료면 nil.
    @MainActor var card: LeeoPlan? {
        guard self > .free else { return nil }
        return LeeoPlan(id: self == .pro ? "pro" : "plus", name: name,
                        features: pages.map { .init(icon: ["rigs": "shippingbox.fill", "sync": "arrow.triangle.2.circlepath.icloud.fill"][$0.id] ?? "sparkles", title: $0.title, detail: $0.detail) })
    }
}
