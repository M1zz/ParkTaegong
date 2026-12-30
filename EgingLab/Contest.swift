import GameKit
import LeeoKit
import Observation
import SwiftUI

/// The month's contest on Game Center: the five heaviest squid of the month, weighed together as a tournament does.
/// The angler enters by fishing; nothing is sent until they are signed in to Game Center.
@MainActor
@Observable
final class Contest {
    /// The recurring leaderboard in App Store Connect: 30 days, sent as whole grams and shown there as kg, the highest wins.
    static let board = "com.leeo.EgingLab.month"
    static let fish = 5

    struct Standing: Equatable {
        let name: String
        let grams: Int
        let rank: Int
    }

    private(set) var isIn = false               // signed in to Game Center
    private(set) var champion: Standing?        // of this month so far
    private(set) var last: Standing?            // of the month before
    private(set) var mine: Standing?
    private(set) var ends: Date?
    private(set) var grams = 0                  // what the angler's five weigh, with or without Game Center
    var canSignIn: Bool { door != nil }
    private var door: UIViewController?
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private var wantsAnother = false

    nonisolated init() {}

    /// The heaviest five landed from `start` until `end`, in grams.
    static func grams(_ entries: [CatchLog.Entry], from start: Date, to end: Date) -> Int {
        entries.filter { $0.date >= start && $0.date < end }.map { Int(($0.weightKg * 1000).rounded()) }.sorted(by: >).prefix(fish).reduce(0, +)
    }

    /// Signs in quietly if the phone already is. If not, the sign-in screen waits until the angler asks for it.
    func start(_ log: CatchLog) {
        weigh(log)
        GKLocalPlayer.local.authenticateHandler = { [weak self] door, _ in
            MainActor.assumeIsolated {
                guard let self, log.saves else { return }       // not over a staged screenshot
                self.door = door
                self.isIn = GKLocalPlayer.local.isAuthenticated
                if self.isIn { self.refresh(log) }
            }
        }
    }

    func signIn() {
        guard let door, var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        while let next = top.presentedViewController { top = next }
        top.present(door, animated: true)
    }

    func showBadges() { GKAccessPoint.shared.trigger(state: .achievements) {} }

    /// Tells Game Center how far each badge has come, and only when it has come further than was last told.
    private func pin(_ log: CatchLog) async {
        var told = UserDefaults.standard.dictionary(forKey: "badgesTold") as? [String: Double] ?? [:]
        let news = Badge.allCases.compactMap { badge -> GKAchievement? in
            let percent = (badge.progress(log.entries) * 100).rounded(.down)
            guard percent > told[badge.id] ?? 0 else { return nil }
            let achievement = GKAchievement(identifier: badge.id)
            achievement.percentComplete = percent
            achievement.showsCompletionBanner = true
            return achievement
        }
        guard !news.isEmpty, (try? await GKAchievement.report(news)) != nil else { return }
        for achievement in news { told[achievement.identifier] = achievement.percentComplete }
        UserDefaults.standard.set(told, forKey: "badgesTold")
    }

    func showBoard() { GKAccessPoint.shared.trigger(leaderboardID: Self.board, playerScope: .global, timeScope: .allTime) {} }

    /// Until the board says when its month runs, the calendar's.
    private func weigh(_ log: CatchLog) {
        guard let month = Calendar.current.dateInterval(of: .month, for: .now) else { return }
        grams = Self.grams(log.entries, from: month.start, to: month.end)
    }

    /// Enters the five as they stand and reads the board. Worked out anew from the log each time, so a squid landed
    /// without a signal is entered the next time there is one.
    func refresh(_ log: CatchLog) {
        guard log.saves else { return }         // examples staged for a screenshot
        if ends == nil { weigh(log) }
        guard isIn else { return }
        guard !isAsking else { wantsAnother = true; return }
        isAsking = true
        Task {
            try? await ask(log)
            isAsking = false
            if wantsAnother { wantsAnother = false; refresh(log) }
        }
    }

    private func ask(_ log: CatchLog) async throws {
        await pin(log)
        guard let board = try await GKLeaderboard.loadLeaderboards(IDs: [Self.board]).first, let start = board.startDate,
              start <= .now else { return }         // the first month has not begun
        let end = start.addingTimeInterval(board.duration)
        ends = end
        grams = Self.grams(log.entries, from: start, to: end)
        if grams > 0 { try await board.submitScore(grams, context: 0, player: GKLocalPlayer.local) }
        let (me, top, _) = try await board.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1))
        champion = top.first.map(Self.standing)
        mine = me.map(Self.standing)
        if let before = try await board.loadPreviousOccurrence() {
            last = try await before.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)).1.first.map(Self.standing)
        }
    }

    private static func standing(_ entry: GKLeaderboard.Entry) -> Standing {
        Standing(name: entry.player.displayName, grams: entry.score, rank: entry.rank)
    }

    #if DEBUG
    func stage(korean: Bool) {
        isIn = true
        champion = Standing(name: korean ? "먼바다" : "Farwater", grams: 7420, rank: 1)
        last = Standing(name: korean ? "물때표" : "TideTable", grams: 8130, rank: 1)
        mine = Standing(name: "", grams: 3110, rank: 12)
        grams = 3110
        ends = Date.now.addingTimeInterval(11 * 86_400)
    }
    #endif
}

/// The month's contest, at the head of the collection.
struct ContestSection: View {
    let contest: Contest

    var body: some View {
        Section {
            if let champion = contest.champion {
                row("crown.fill", .yellow, champion.name, kilos(champion.grams))
            } else if contest.isIn {
                Text("아직 아무도 없어요. 한 마리만 낚아도 일등이에요").font(.subheadline).foregroundStyle(.secondary)
            }
            row("figure.fishing", .teal, "내 다섯 마리".localized,
                [kilos(contest.grams), contest.mine.map { String(format: "%d위".localized, $0.rank) }].compactMap { $0 }.joined(separator: " · "))
            if let last = contest.last {
                row("trophy.fill", .orange, String(format: "지난달 %@".localized, last.name), kilos(last.grams))
            }
            if contest.isIn {
                Button { contest.showBoard() } label: { Label("순위 모두 보기", systemImage: "list.number").font(.subheadline) }
                Button { contest.showBadges() } label: { Label("내 뱃지 보기", systemImage: "medal.fill").font(.subheadline) }
            } else if contest.canSignIn {
                Button { contest.signIn() } label: { Label("게임센터로 참가하기", systemImage: "gamecontroller.fill").font(.headline) }
                    .listRowBackground(Color.teal.opacity(0.75))
            } else {
                Text("아이폰 설정에서 게임센터에 로그인하면 참가할 수 있어요").font(.subheadline).foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("이달의 박태공").font(.headline)
                Spacer()
                if let ends = contest.ends {
                    Text(String(format: "%@까지".localized, ends.formatted(.dateTime.month().day())))
                }
            }
            .textCase(nil)
        } footer: {
            Text("이달에 낚은 가장 무거운 다섯 마리의 무게를 더해 겨룹니다. 낚으면 저절로 올라가고, 게임센터 이름이 다른 사람에게 보입니다.")
        }
        .listRowBackground(Board.row)
    }

    private func row(_ symbol: String, _ color: Color, _ name: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 30)
            Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 8)
            Text(value).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary).fixedSize().leeoRolling(value)
        }
        .accessibilityElement(children: .combine)
    }

    private func kilos(_ grams: Int) -> String { String(format: "%.2f kg", Double(grams) / 1000) }
}
