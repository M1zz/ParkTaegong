import SwiftUI

/// Today's sea: where to go, at what hour, and what the water is like there. All that the tackle is chosen by.
struct SeaSheet: View {
    let sim: EgingSimulation
    @Binding var place: Place
    @Binding var light: Light
    let openGear: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sea = sim.sea
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) { ForEach(Place.allCases) { card($0) } }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    Picker("시간", selection: $light) {
                        ForEach(Light.allCases) { Text($0.label.localized).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(sea.place.character.localized)
                }
                Section {
                    fact("figure.fishing", "오징어 거리", sea.schoolLabel, sea.schoolAdvice)
                    fact("eye", "물색", sea.water.label, sea.colorAdvice)
                    fact("water.waves.and.arrow.trianglehead.up", "조류", sea.currentLabel, sea.currentAdvice)
                    fact("arrow.down.to.line", "수심", String(format: "%.0fm", sim.depthAtSchool),
                         String(format: "지금 채비로 바닥까지 약 %.0f초".localized, sim.secondsToBottom))
                } header: {
                    HStack {
                        Text("오늘의 바다")
                        Spacer()
                        Text("\(Date.now.formatted(.dateTime.month().day().weekday())) · \(sea.tideLabel.localized)")
                            .fontWeight(.regular)
                    }
                    .textCase(nil)
                }
                Section("여기서 나오는 것") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 18) {
                            ForEach(sea.kinds) { species in
                                VStack(spacing: 6) {
                                    SquidPicture(species: species, size: species.sizes[species.sizes.count - 1], found: true)
                                        .frame(width: 92, height: 44)
                                    Text(species.name.localized).font(.caption.weight(.semibold))
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("지금 에기") {
                    Button {
                        dismiss()
                        openGear()
                    } label: {
                        HStack(spacing: 12) {
                            GearPicture(item: .egi(sim.egi))
                                .frame(width: 84, height: 58)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(sim.egi.colorLabel.localized).font(.subheadline.weight(.semibold))
                                Text(sea.verdict(on: sim.egi).localized).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .tint(.white)
            .navigationTitle("출조")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func card(_ choice: Place) -> some View {
        let chosen = place == choice
        return Button { place = choice } label: {
            VStack(spacing: 8) {
                Image(systemName: choice.symbol).font(.system(size: 24, weight: .medium)).frame(height: 30)
                Text(choice.name.localized)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(chosen ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(chosen ? Color.teal.opacity(0.35) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.teal.opacity(chosen ? 0.9 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func fact(_ symbol: String, _ title: String, _ value: String, _ advice: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).foregroundStyle(.teal).frame(width: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title.localized).foregroundStyle(.secondary)
                    Spacer()
                    Text(value.localized).fontWeight(.semibold)
                }
                .font(.subheadline)
                Text(advice.localized).font(.subheadline)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// What the numbers of the sea mean to someone choosing tackle. Every line here is true of the simulation.
extension Sea {
    var kinds: [Species] { Species.allCases.filter(place.residents(light).contains) }

    var tideLabel: String { tide > 0.45 ? "만조" : tide < -0.45 ? "간조" : rising ? "들물" : "날물" }

    private var farness: Double {
        guard let school else { return 0.5 }
        return (school - place.reach.lowerBound) / (place.reach.upperBound - place.reach.lowerBound)
    }
    var schoolLabel: String { farness < 0.34 ? "가까이" : farness < 0.67 ? "중간" : "멀리" }
    var schoolAdvice: String {
        farness < 0.34 ? "먹이를 따라 발앞까지 들어왔어요. 물 위 거품 줄까지 가볍게 던지세요"
            : farness < 0.67 ? "너무 멀지 않아요. 물 위 거품 줄을 보고 던지세요"
            : "깊은 쪽으로 빠져 있어요. 물 위 거품 줄까지 힘껏 던지세요"
    }

    var colorAdvice: String {
        switch (light, water) {
        case (.day, .clear): "반짝이는 내추럴 · 투명한 색이 잘 보여요"
        case (.day, .stained): "흐려서 반짝임이 덜 보여요. 윤곽이 진한 색이나 래틀도 좋아요"
        case (.dusk, .clear): "빛이 약해요. 오렌지 · 퍼플처럼 윤곽이 진한 색이 잘 보여요"
        case (.dusk, .stained): "어둡고 흐려요. 윤곽이 가장 진한 색을 쓰세요"
        case (.night, .clear): "어두워요. 스스로 빛나는 야광이 멀리서도 보여요"
        case (.night, .stained): "어둡고 흐려요. 야광이 낫고, 윤곽이 진한 색이 그다음이에요"
        }
    }

    var currentLabel: String { current < 0.3 ? "약함" : current < 0.65 ? "보통" : "셈" }
    var currentAdvice: String {
        current < 0.3 ? (place == .harbor ? "얕고 잔잔해요. 천천히 가라앉는 섈로우가 좋아요" : "물이 거의 멈췄어요. 노멀이나 섈로우로 천천히 보여 주세요")
            : current < 0.65 ? "노멀이면 어디든 무난해요"
            : "가벼운 에기는 떠밀려요. 무거운 딥과 가는 줄이 좋아요"
    }

    func verdict(on egi: Egi) -> String {
        let appeal = egi.appeal(light: light, water: water)
        let best = GearCatalog.egis.map { $0.appeal(light: light, water: water) }.max() ?? 1
        return appeal > 0.88 * best ? "오늘 물색에 잘 맞는 색이에요"
            : appeal > 0.65 * best ? "오늘 물색에 무난한 색이에요" : "오늘 물속에서는 잘 안 보이는 색이에요"
    }

    /// The sea in one line, to keep in sight while choosing tackle.
    var summary: String {
        [light.label, water.label].map(\.localized).joined(separator: " · ") + " · " + "조류".localized + " " + currentLabel.localized
            + " · " + schoolLabel.localized
    }
}

extension EgingSimulation {
    var depthAtSchool: Double { seabedDepth(at: sea.school ?? 25) }
    /// After a cast, with the line running free.
    var secondsToBottom: Double { depthAtSchool / (terminalSink * (bailOpen ? 1 : Self.freeFall)) }
}
