import AppIntents
import Foundation

/// "Siri야, 박태공에서 오늘 바다 어때" — 앱을 열지 않고 오늘의 물때 · 물색 · 조류 · 바람을 한 줄로 듣는다.
/// 마지막으로 고른 낚시터와 시간대의 바다다.
struct TodaySeaIntent: AppIntent {
    static let title: LocalizedStringResource = "오늘 바다"
    static let description = IntentDescription("마지막으로 고른 낚시터의 오늘 바다를 한 줄로 알려 줍니다.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let store = UserDefaults.standard
        let place = store.string(forKey: "place").flatMap(Place.init) ?? .breakwater
        let light = store.string(forKey: "hour").flatMap(Light.init) ?? .dusk
        let line = place.name.localized + " · " + Sea.on(.now, at: place, light).summary
        return .result(value: line, dialog: IntentDialog(stringLiteral: line))
    }
}

/// "이달의 조과" — 이달의 박태공에 오르는 숫자: 이번 달 가장 무거운 다섯 마리의 합.
struct MonthCatchIntent: AppIntent {
    static let title: LocalizedStringResource = "이달의 조과"
    static let description = IntentDescription("이번 달에 낚은 가장 무거운 다섯 마리의 무게 합을 알려 줍니다.")

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        guard let month = Calendar.current.dateInterval(of: .month, for: .now) else { return .result(value: 0, dialog: "이번 달은 아직 낚은 것이 없어요.") }
        let kilos = Double(Contest.grams(CatchLog().entries, from: month.start, to: month.end)) / 1000
        guard kilos > 0 else { return .result(value: 0, dialog: "이번 달은 아직 낚은 것이 없어요.") }
        return .result(value: kilos, dialog: "이번 달 가장 무거운 다섯 마리는 모두 \(kilos.formatted(.number.precision(.fractionLength(2))))kg이에요.")
    }
}

struct ParkTaegongShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TodaySeaIntent(),
                    phrases: ["\(.applicationName)에서 오늘 바다 어때", "\(.applicationName) 오늘 바다"],
                    shortTitle: "오늘 바다", systemImageName: "water.waves")
        AppShortcut(intent: MonthCatchIntent(),
                    phrases: ["\(.applicationName) 이달의 조과", "\(.applicationName)에서 이번 달 얼마나 잡았어"],
                    shortTitle: "이달의 조과", systemImageName: "scalemass")
    }
}
