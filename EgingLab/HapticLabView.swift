import SwiftUI

/// Hidden haptic tuning screen (long-press the rod tip close-up for 1.5 s).
/// Plays each event with a chosen sensitivity and shows the exact values sent to Core Haptics.
struct HapticLabView: View {
    let model: GameModel
    @Environment(\.dismiss) private var dismiss

    private static let strengths: [(label: String, path: WritableKeyPath<FeelTuning, Double>)] = [
        ("전체", \.master),
        ("캐스팅 (낚싯대 휨 · 줄 풀림)", \.cast),
        ("가라앉는 줄의 떨림 · 바닥", \.line),
        ("릴 톱니", \.reel),
        ("샤크리 무게", \.jerk),
        ("건드림 · 입질", \.bite),
        ("파이팅 당김", \.fight),
        ("드랙 클릭", \.drag),
        ("소리 크기", \.sound)
    ]

    @State private var sensitivity: Double
    @State private var reel: Reel

    init(model: GameModel) {
        self.model = model
        _sensitivity = State(initialValue: model.sim.sensitivity)
        _reel = State(initialValue: model.sim.reel)
    }

    private static let events: [(label: String, event: SimEvent)] = [
        ("바닥 착지", .bottomTouch),
        ("샤크리", .jerk(rattle: false)),
        ("래틀 샤크리", .jerk(rattle: true)),
        ("이카펀치", .punch),
        ("입질", .bite),
        ("훅셋", .hookset),
        ("오징어가 참 (0.3kg)", .jet(force: 0.3)),
        ("오징어가 참 (1kg)", .jet(force: 1)),
        ("오징어가 참 (2kg)", .jet(force: 2)),
        ("드랙 소리", .dragTick),
        ("랜딩", .landed),
        ("놓침", .lost)
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "감도 %.3f".localized, sensitivity))
                            .font(.headline.monospacedDigit())
                        Slider(value: $sensitivity, in: 0...1)
                    }
                    Picker("릴 (드랙 소리)", selection: $reel) {
                        ForEach(GearCatalog.reels) { reel in
                            Text(String(format: "%@ · 부드러움 %.2f".localized, reel.name.localized, reel.dragSmoothness)).tag(reel)
                        }
                    }
                } header: {
                    Text("감도 = 로드 감도 × 라인 감도")
                }

                Section {
                    ForEach(Self.strengths, id: \.label) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(format: "%@  %.2f", item.label.localized, model.tuning[keyPath: item.path]))
                                .font(.caption.monospacedDigit())
                            Slider(value: Binding(get: { model.tuning[keyPath: item.path] },
                                                  set: { model.tuning[keyPath: item.path] = $0 }),
                                   in: 0...2)
                        }
                    }
                    Button("모두 1.0 으로 되돌리기") { model.tuning = FeelTuning() }
                } header: {
                    Text("신호별 세기 (게임에 바로 반영, 저장됨)")
                }

                Section("로드 × 라인 조합") {
                    ForEach(GearCatalog.rods) { rod in
                        HStack(spacing: 8) {
                            Text(rod.name.localized)
                                .font(.caption)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(GearCatalog.lines) { line in
                                comboButton(rod: rod, line: line)
                            }
                        }
                    }
                }

                Section("이벤트 (눌러서 재생)") {
                    ForEach(Self.events, id: \.label) { item in
                        eventRow(item.label, item.event)
                    }
                }
            }
            .navigationTitle("햅틱 튜닝")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func comboButton(rod: Rod, line: Line) -> some View {
        let value = rod.sensitivity * line.sensitivity
        let selected = abs(value - sensitivity) < 0.0005
        return Button {
            sensitivity = value
        } label: {
            VStack(spacing: 1) {
                Text(String(format: "PE%.1f", line.pe))
                    .font(.caption2)
                Text(String(format: "%.2f", value))
                    .font(.caption.monospacedDigit().weight(.semibold))
            }
            .frame(width: 48)
            .padding(.vertical, 4)
            .background(selected ? Color.teal.opacity(0.6) : Color.white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func eventRow(_ label: String, _ event: SimEvent) -> some View {
        let taps = HapticRecipe.taps(for: event, sensitivity: sensitivity, dragSmoothness: reel.dragSmoothness,
                                     tuning: model.tuning)
        return Button {
            model.playTuning(event, sensitivity: sensitivity, dragSmoothness: reel.dragSmoothness)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(label.localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                if taps.isEmpty {
                    Text("이 감도에서는 손에 전달되지 않음")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(taps.indices, id: \.self) { index in
                    let tap = taps[index]
                    Text(String(format: "t %.2fs · 세기 %.3f · 날카로움 %.3f".localized,
                                tap.time, min(1, tap.intensity), min(1, max(0, tap.sharpness))))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
