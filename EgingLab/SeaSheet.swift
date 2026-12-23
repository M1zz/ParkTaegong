import SwiftUI

/// Today's trip: where to go and at what hour, what is thought to be where, what to tie on for it, and the weather.
struct SeaSheet: View {
    let sim: EgingSimulation
    let purse: Purse
    let log: CatchLog
    @Binding var place: Place
    @Binding var trip: Trip?
    @Binding var light: Light
    let skies: (Light) -> Sea.Sky       // the forecast for each hour of today
    let openGear: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var looking: GearPicture.Item?
    // `-viewing offshore` opens the sheet looking that place over.
    @State private var viewing = UserDefaults.standard.string(forKey: "viewing").flatMap(Place.init)      // a place being looked over before going there
    @State private var boarding: Trip?      // and the boat looked at for it
    @AppStorage("target") private var wanted = Species.bigfin

    /// What they are after, or if it does not live here, what most does.
    private var target: Species { sim.sea.kinds.contains(wanted) ? wanted : sim.sea.kinds[0] }

    var body: some View {
        let sea = sim.sea
        NavigationStack {
            List {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(Place.allCases) { choice in
                            card("\(choice.name.localized), \(fare(choice))", chosen: place == choice, viewed: viewing == choice, photo: "place-" + choice.rawValue) {
                                withAnimation {
                                    // The place they are at has nothing more to tell, unless there are other boats to change to.
                                    viewing = viewing == choice ? nil : choice
                                    boarding = choice == place ? sim.sea.spot : nil
                                }
                            } content: {
                                Image(systemName: choice.symbol).font(.system(size: 24, weight: .medium)).frame(height: 30)
                                VStack(spacing: 2) {
                                    Text(choice.name.localized).font(.subheadline.weight(.semibold))
                                    Text(fare(choice)).font(.body.monospacedDigit()).opacity(0.85)
                                }
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            }
                        }
                    }
                    .padding(.horizontal, 4).padding(.top, 4)     // room for the ring round the chosen card, which the row would cut at its edge
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    if let there = viewing { preview(there) }
                    // The hour, and what the weather will be at it.
                    HStack(spacing: 10) {
                        ForEach(Light.allCases) { choice in
                            let then = Sea(light: choice, sky: skies(choice))
                            let out = sea.spot?.hours.contains(choice) ?? true     // a boat is out only at its own hours
                            // Each hour in its own sky: noon blue, the red of dusk, the dark.
                            let sky: [Color] = choice == .day ? [Color(red: 0.25, green: 0.6, blue: 0.95), Color(red: 0.1, green: 0.35, blue: 0.6)]
                                : choice == .dusk ? [Color(red: 0.95, green: 0.5, blue: 0.25), Color(red: 0.45, green: 0.2, blue: 0.45)]
                                : [Color(red: 0.12, green: 0.16, blue: 0.4), Color(red: 0.03, green: 0.05, blue: 0.15)]
                            card("\(choice.label.localized), \(then.skyLabel.localized)", chosen: light == choice, sky: sky) { if out { light = choice } } content: {
                                HStack(spacing: 6) {
                                    Image(systemName: choice.symbol)
                                    if then.sky != .fair { Image(systemName: then.skySymbol) }
                                }
                                .font(.system(size: 24, weight: .heavy))
                                .symbolRenderingMode(.multicolor)
                                .frame(height: 28)
                                Text(choice.label.localized).font(.body.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .opacity(out ? 1 : 0.3)
                            .disabled(!out)
                        }
                    }
                    .padding(.horizontal, 4)
                    .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                } footer: {
                    Text((sea.spot?.character ?? sea.place.character).localized)
                }
                .listRowBackground(Board.row)
                Section {
                    GroundsMap(sim: sim, target: target) { wanted = $0 }
                        .frame(height: 190)
                        .listRowInsets(EdgeInsets())
                    ForEach(sea.kinds) { kind($0) }
                    if let left = sim.stock["chum"], left > 0 || sim.isBaited {
                        Button { withAnimation { sim.scatter() }; purse.keep(sim) } label: {
                            Label(sim.isBaited ? "밑밥이 퍼져 먹이가 모였어요".localized : String(format: "밑밥 뿌리기 · %d개 남음".localized, left), systemImage: "aqi.medium")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(sim.isBaited ? Color.secondary : .teal)
                        }
                        .disabled(sim.isBaited || sim.phase != .ready)
                    }
                } header: {
                    Text("어군 짐작").textCase(nil)
                } footer: {
                    Text(sea.schoolAdvice.localized)
                }
                .listRowBackground(Board.row)
                rig
                Section {
                    fact(sea.skySymbol, "날씨", sea.skyLabel.localized, sea.skyAdvice)
                    fact("wind", "바람", "\(sea.windLabel.localized) \(String(format: "%.0fm/s", sea.wind))", sea.windAdvice)
                    fact("water.waves", "파도", String(format: "%.1fm", sea.wave), sea.waveAdvice)
                    fact("eye", "물색", sea.water.label.localized, sea.colorAdvice)
                    fact("water.waves.and.arrow.trianglehead.up", "조류", sea.currentLabel.localized, sea.currentAdvice)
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
                .listRowBackground(Board.row)
            }
            .tint(.white)
            .navigationDestination(item: $looking) { WareView(item: $0, sim: sim) }
            .board("출조") { dismiss() }
        }
        .preferredColorScheme(.dark)
    }

    /// The lure to buy for it, if it would take nothing in the box today.
    private func wanted(by species: Species) -> String? {
        let taken = GearCatalog.egis.filter { sim.refusal(of: species, egi: $0, line: GearCatalog.lines[0]) == nil }
        guard !taken.contains(where: sim.owns), let lure = taken.min(by: { $0.cost < $1.cost }) else { return nil }
        return String(format: "상점에서 %@ 사기".localized, lure.name.localized)
    }

    private func fare(_ place: Place) -> String {
        // Where boats go, the cheapest of them.
        let fares = place.trips.map(\.fare), least = fares.min() ?? place.fare
        return least == 0 ? "무료".localized : fares.max() == least ? least.won : least.won + "~"
    }

    /// A place looked over before any money is spent: what it is like, who lives there at this hour and how deep it is.
    /// Where boats go there is one to choose. Only the button goes there, and takes the fare.
    private func preview(_ there: Place) -> some View {
        let boat = there.trips.contains { $0 == boarding } ? boarding : there.trips.first
        let hour = boat.map { $0.hours.contains(light) ? light : $0.hours[0] } ?? light
        let crowd = boat?.residents(hour) ?? there.residents(hour), kinds = Species.allCases.filter(crowd.contains)
        let isHere = there == place && boat == sim.sea.spot, water = Sea(place: there, trip: boat)
        return VStack(alignment: .leading, spacing: 10) {
            // What it looks like there.
            Color.clear.frame(height: 150)
                .overlay { Image("place-" + there.rawValue).resizable().scaledToFill() }
                .overlay(alignment: .bottomLeading) {
                    Text(there.name.localized).font(.title2.weight(.black)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 4).padding(12)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            ForEach(there.trips) { choice in
                Button { withAnimation { boarding = choice } } label: {
                    HStack {
                        Image(systemName: choice == boat ? "largecircle.fill.circle" : "circle").foregroundStyle(choice == boat ? .teal : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(choice.name.localized).font(.body.weight(.heavy))
                            // Who each one is out for, said on its own row: not only for the one chosen.
                            let met = choice.residents(choice.hours.contains(light) ? light : choice.hours[0])
                            // What it is out for first: the commonest there leads.
                            let most = Species.allCases.filter(met.contains).sorted { a, b in met.count { $0 == a } > met.count { $0 == b } }
                            Text(most.map(\.name.localized).joined(separator: " · "))
                                .font(.body).foregroundStyle(choice == boat ? Board.gold : .white.opacity(0.8))
                            Text((choice.hours.map(\.label.localized) + (choice.weekdays.map { [days($0)] } ?? [])).joined(separator: " · "))
                                .font(.body).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(choice.fare == 0 ? "무료".localized : choice.fare.won).font(.body.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == boat ? .isSelected : [])
            }
            if !there.trips.isEmpty { Divider() }
            Text((boat?.character ?? there.character).localized).font(.body)
            if there.trips.isEmpty { Text(kinds.map(\.name.localized).joined(separator: " · ")).font(.body).foregroundStyle(.secondary) }
            HStack {
                Text("수심").foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.0f–%.0fm", water.depth(at: there.reach.lowerBound), water.depth(at: there.reach.upperBound))).fontWeight(.semibold)
            }
            .font(.subheadline)
            // What stands between them and the place: the boat's hour, or the rest the rocks ask for.
            TimelineView(.periodic(from: .now, by: 5)) { real in
                let now = GameClock.time(at: real.date)
                VStack(alignment: .leading, spacing: 10) {
                    if there.isAfloat, let boat {
                        seat(on: boat, isHere: isHere, now: now)
                    } else if !isHere {
                        let rest = there == .rocks && place != .rocks ? purse.rocksOpen.timeIntervalSince(now) : 0
                        if rest > 0 {
                            note(String(format: "갯바위는 다녀오면 쉬어야 해요.\n%@ 뒤에 다시 갈 수 있어요.".localized, span(rest)))
                        } else if there == .rocks, place != .rocks {
                            Text(String(format: "뱃삯은 없지만, 내려오면 %@ 쉬어야 다시 갈 수 있어요.".localized, span(Place.rocksRest)))
                                .font(.body).foregroundStyle(.secondary)
                        }
                        go("떠나기 · 무료".localized, dim: rest > 0) { leave(for: there, by: boat, at: hour) }
                            .disabled(rest > 0)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// A boat is booked for an hour it leaves at, boarded once it has left, and left when it comes back.
    @ViewBuilder
    private func seat(on boat: Trip, isHere: Bool, now: Date) -> some View {
        // The game's own clock, which the boats keep: an hour of it is five minutes.
        Label(String(format: "바다 시계 %@".localized, now.formatted(.dateTime.weekday().hour().minute())), systemImage: "clock.fill")
            .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(Board.gold)
        let stay = span(boat.place.stay)
        if let held = purse.booking, held.returns > now {
            let leaving = held.leaves.formatted(.dateTime.weekday().hour().minute())
            if held.trip != boat {
                note(String(format: "이미 예약한 배가 있어요.\n%@ · %@ 출항".localized, held.trip.name.localized, leaving))
            } else if !held.isOut(at: now) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "자리를 잡았어요 · %@ 출항까지".localized, leaving)).font(.body.weight(.semibold)).foregroundStyle(.secondary)
                    Text(span(held.leaves.timeIntervalSince(now))).font(.title.weight(.black).monospacedDigit()).foregroundStyle(Board.gold)
                        .contentTransition(.numericText())
                }
                Text(String(format: "출항하면 %@ 동안 낚시할 수 있어요.".localized, stay)).font(.body).foregroundStyle(.secondary)
                rigsAboard
                go(String(format: "예약 취소 · %@ 환불".localized, boat.fare.won), dim: true) { withAnimation { purse.cancel() } }
            } else if isHere {
                note(String(format: "배는 %@ 뒤에 돌아와요.".localized, span(held.returns.timeIntervalSince(now))))
            } else {
                go(String(format: "승선하기 · %@ 남음".localized, span(held.returns.timeIntervalSince(now))), dim: false) {
                    leave(for: boat.place, by: boat, at: boat.light(leavingAt: Calendar.current.component(.hour, from: held.leaves)))
                }
            }
        } else {
            let short = boat.fare - purse.money
            if let next = boat.departures(after: now, count: 1).first {
                // Not a door shut in the face: how long until it opens.
                VStack(alignment: .leading, spacing: 2) {
                    Text("다음 배 출항까지").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                    Text(span(next.timeIntervalSince(now))).font(.title.weight(.black).monospacedDigit()).foregroundStyle(Board.gold)
                        .contentTransition(.numericText())
                }
            }
            Text(String(format: "자리를 잡아 두면 그 시각에 떠나 %@ 동안 낚시해요.".localized, stay))
                .font(.body).foregroundStyle(.secondary)
            rigsAboard
            if short > 0 {
                note(String(format: "%@이 모자라요.\n잡은 것을 어시장에 팔아 모아 보세요.".localized, short.won))
            }
            ForEach(boat.departures(after: now), id: \.self) { leaves in
                go(String(format: "%@ 배 · %@ 뒤 · %@".localized, leaves.formatted(.dateTime.weekday().hour().minute()), span(leaves.timeIntervalSince(now)), boat.fare.won), dim: short > 0) {
                    withAnimation { _ = purse.book(boat, leaving: leaves) }
                }
                .disabled(short > 0)
            }
        }
    }

    /// What goes aboard with them: the rigs in the box. It is said before the boat leaves, while there is time to make some up.
    private var rigsAboard: some View {
        Label(sim.rigs.isEmpty ? "배에서는 채비를 새로 꾸릴 수 없어요. 떠나기 전에 장비 화면에서 채비를 담아 두세요.".localized
              : String(format: "담아 둔 채비 %d개를 가져가요. 배에서는 이 채비로만 바꿀 수 있어요.".localized, sim.rigs.count), systemImage: "shippingbox.fill")
            .font(.body).foregroundStyle(sim.rigs.isEmpty ? .orange : .secondary)
    }

    /// Goes there. Whoever comes down from the rocks has to rest before going out to them again.
    private func leave(for there: Place, by boat: Trip?, at hour: Light) {
        if place == .rocks, there != .rocks { purse.leaveRocks() }
        light = hour
        trip = boat
        place = there
        withAnimation { viewing = nil }
    }

    private func go(_ title: String, dim: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
        }
        .buttonStyle(Chunky(color: dim ? Color(red: 0.2, green: 0.26, blue: 0.34) : Color(red: 0.1, green: 0.5, blue: 0.55)))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.body.weight(.semibold)).foregroundStyle(.orange)
    }

    /// So long of the game's time, said as what the player will wait: in hours and minutes of their own.
    private func span(_ game: TimeInterval) -> String {
        let seconds = GameClock.wait(game)
        return Duration.seconds(max(60, (seconds / 60).rounded(.up) * 60)).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }

    /// The days of the week, by name.
    private func days(_ weekdays: [Int]) -> String {
        String(format: "%@ 출항".localized, weekdays.map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: " · "))
    }

    /// One kind that lives here: roughly how far out, how deep and how many. Touch it to go after it.
    private func kind(_ species: Species) -> some View {
        let chosen = species == target
        return Button { wanted = species } label: {
            HStack(spacing: 12) {
                SquidPicture(species: species, size: species.sizes[species.sizes.count - 1], found: true)
                    .frame(width: 64, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(species.name.localized).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    Text(sim.sea.whereabouts(of: species)).font(.caption).foregroundStyle(.secondary)
                    if let why = sim.refusal(of: species) {     // with what is on the rod now
                        Text(wanted(by: species) ?? why.short.localized).font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                }
                Spacer()
                Image(systemName: chosen ? "scope" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(chosen ? .teal : Color.white.opacity(0.2))
            }
        }
        .listRowBackground(chosen ? Color.teal.opacity(0.3) : Board.row)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// What to tie on for the one they are after, why, and one touch to do it.
    private var rig: some View {
        let best = Tackle.best(for: target, in: sim), done = best.fits(sim)
        let parts: [(GearPicture.Item, String)] = [
            (.egi(best.egi), "\(best.egi.name.localized) · \(best.egi.colorLabel.localized)"), (.rod(best.rod), best.rod.name.localized), (.reel(best.reel), best.reel.name.localized),
            (.line(best.line), String(format: "PE %.1f호".localized, best.line.pe) + " · " + String(format: "드랙 %.1fkg".localized, best.drag))]
        return Section {
            ForEach(parts.indices, id: \.self) { i in
                Button { looking = parts[i].0 } label: { HStack(spacing: 12) {
                    GearPicture(item: parts[i].0)
                        .frame(width: 64, height: 44)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(parts[i].1).font(.subheadline.weight(.semibold))
                        Text(best.reasons[i].localized).font(.caption).foregroundStyle(.secondary)
                    }
                } }
                .accessibilityElement(children: .combine)
            }
            Button { withAnimation { best.put(on: sim) } } label: {
                Label(done ? "이 채비를 하고 있어요" : "이 채비로 바꾸기", systemImage: done ? "checkmark" : "arrow.triangle.2.circlepath")
                    .font(.headline)
                    .foregroundStyle(done ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .disabled(done || !sim.mayRig)       // on a boat there is only what was made up beforehand
            .listRowBackground(done || !sim.mayRig ? Board.row : Color.teal.opacity(0.75))
            Button {
                dismiss()
                openGear()
            } label: {
                HStack {
                    Text("장비 직접 고르기").font(.subheadline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
        } header: {
            Text(String(format: "%@ 채비".localized, target.name.localized)).textCase(nil)
        } footer: {
            // What the notebook has of it: until a leaf is written there, only what everyone knows.
            let book = Notebook(target, in: log.entries)
            Text((book.knows(.way) ? target.method : target.hint).localized + "\n"
                 + (book.knows(.bite) ? target.take.sign.localized : String(format: "%d마리 더 잡으면 수첩에 입질이 적혀요".localized, Notebook.Leaf.bite.needs - book.count)))
        }
        .listRowBackground(Board.row)
    }

    /// `photo`: a picture of the place behind what is written, darkened so that it can still be read.
    private func card(_ label: String, chosen: Bool, viewed: Bool = false, photo: String? = nil, sky: [Color]? = nil, choose: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return Button(action: choose) {
            VStack(spacing: 6, content: content)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.8), radius: 3)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background {
                if let photo {
                    Color.clear.overlay { Image(photo).resizable().scaledToFill() }
                        .overlay(Color.black.opacity(chosen || viewed ? 0.25 : 0.5))
                        .clipShape(shape)
                } else {
                    shape.fill(LinearGradient(colors: sky ?? [Color(red: 0.12, green: 0.3, blue: 0.42), Color(red: 0.07, green: 0.18, blue: 0.27)], startPoint: .top, endPoint: .bottom))
                        .overlay(shape.fill(.black.opacity(chosen ? 0 : 0.35)))
                }
            }
            // A tile with a lip under it: the chosen one rimmed in brass, the one being looked over in teal.
            .overlay(shape.strokeBorder(chosen ? Board.gold : viewed ? Color.teal : Color.white.opacity(0.3), lineWidth: chosen || viewed ? 3 : 1.5))
            .background { shape.fill(Color.black.opacity(0.7)).offset(y: 4) }
            .padding(.bottom, 4)
            .scaleEffect(chosen ? 1 : 0.97)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.localized)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func fact(_ symbol: String, _ title: String, _ value: String, _ advice: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).foregroundStyle(.teal).frame(width: 30).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title.localized).foregroundStyle(.secondary)
                    Spacer()
                    Text(value).fontWeight(.semibold)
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
    /// Who lives here, the commonest first: what a boat is out for leads its list, and is what is fished for unless they say otherwise.
    var kinds: [Species] {
        let here = residents
        return Species.allCases.filter(here.contains).enumerated()
            .sorted { a, b in
                let more = here.count { $0 == a.element }, fewer = here.count { $0 == b.element }
                return more != fewer ? more > fewer : a.offset < b.offset
            }.map(\.element)
    }

    var tideLabel: String { tide > 0.45 ? "만조" : tide < -0.45 ? "간조" : rising ? "들물" : "날물" }

    private var farness: Double {
        guard let school else { return 0.5 }
        return (school - place.reach.lowerBound) / (place.reach.upperBound - place.reach.lowerBound)
    }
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
            : "가벼운 루어는 떠밀려요. 무거운 딥과 가는 줄이 좋아요"
    }

    var skySymbol: String {
        switch sky {
        case .fair: light == .night ? "moon.stars.fill" : "sun.max.fill"
        case .overcast: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .rain: "cloud.rain.fill"
        case .storm: "cloud.bolt.rain.fill"
        }
    }
    var skyLabel: String {
        switch sky {
        case .fair: "맑음"
        case .overcast: "흐림"
        case .fog: "안개"
        case .rain: "비"
        case .storm: "천둥비"
        }
    }
    var skyAdvice: String {
        switch sky {
        case .fair: light == .day ? "햇빛이 밝아 다들 조심스러워요. 튀지 않는 색으로 천천히" : "하늘이 맑아요"
        case .overcast: light == .day ? "해가 가려 낮에도 경계가 덜해요" : "구름이 덮였어요. 물색을 보고 색을 고르세요"
        case .fog: "안개가 끼면 바람이 잔잔해 입질이 잘 느껴져요"
        case .storm: "물이 흐려지기 쉽고 바람도 세요. 진짜 바다라면 낚싯대를 접고 피해야 해요"
        case .rain: "비 오는 날은 물이 흐려지기 쉽고 바람도 세요"
        }
    }

    var windLabel: String { wind < 2 ? "잔잔함" : headwind > 0.35 ? "앞바람" : headwind < -0.35 ? "뒷바람" : "옆바람" }
    var windAdvice: String {
        wind < 2 ? "줄이 날리지 않아 입질이 잘 느껴져요"
            : headwind > 0.35 && wind > 3.5 ? "덜 날아가지만 먹이도 앞으로 밀려와요. 무거운 루어가 유리해요"
            : headwind < -0.35 && wind > 3.5 ? "바람을 타고 더 멀리 날아가요"
            : wind > 5 ? "줄이 날려 입질이 무뎌져요. 가는 줄이 좋아요" : "낚시하기 좋은 바람이에요"
    }

    var waveAdvice: String {
        wave < 0.35 ? "물결이 없어 줄과 사람을 잘 알아채요"
            : wave < 1 ? "적당한 물결이 줄을 가려 줘요. 낚시하기 좋아요"
            : "물결이 높아 경계는 풀리지만 물이 흐려지기 쉬워요"
    }

    /// About how far, how deep and how many, no closer than an angler could guess.
    func whereabouts(of species: Species) -> String {
        let out = Int(((ground(of: species) ?? 20) / 5).rounded()) * 5, here = residents
        let share = Double(here.count { $0 == species }) / Double(max(1, here.count)), low = species.habits.height.lowerBound
        let layer = species.habits.bottomDweller ? "바닥" : low >= 2 ? "중층" : "바닥 근처"
        return [String(format: "%dm쯤".localized, out), layer.localized, (share > 0.38 ? "많음" : share > 0.2 ? "보통" : "드묾").localized].joined(separator: " · ")
    }

    /// The sea in one line, to keep in sight while choosing tackle.
    var summary: String {
        [light.label, water.label].map(\.localized).joined(separator: " · ") + " · " + "조류".localized + " " + currentLabel.localized
            + " · " + windLabel.localized
    }
}

extension EgingSimulation {
    var depthAtSchool: Double { seabedDepth(at: sea.school ?? 25) }
    /// After a cast, with the line running free.
    var secondsToBottom: Double { depthAtSchool / (terminalSink * (bailOpen ? 1 : Self.freeFall)) }
}
