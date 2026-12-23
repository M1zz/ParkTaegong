import SwiftUI

/// How the game's own pages look: laid on deep water under a brass name plate, with buttons thick enough to press.
/// Nothing of a settings screen about them.
enum Board {
    static let gold = Color(red: 1, green: 0.82, blue: 0.3)
    static let brass = Color(red: 0.72, green: 0.5, blue: 0.16)
    static let deep = Color(red: 0.03, green: 0.07, blue: 0.13)
    /// What a row of a list lies on: a plank of dark water, not the grey of a form.
    static let row = Color(red: 0.07, green: 0.15, blue: 0.23).opacity(0.92)
}

/// Deep water with light coming down through it, behind every page.
struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.2, blue: 0.3), Board.deep, Color(red: 0.01, green: 0.03, blue: 0.07)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                // Shafts of light fanning down from above the page.
                for shaft in 0..<5 {
                    let lean = (CGFloat(shaft) - 2) * 0.22, top = size.width * (0.5 + lean * 0.6)
                    var path = Path()
                    path.move(to: CGPoint(x: top - 14, y: 0))
                    path.addLine(to: CGPoint(x: top + 14, y: 0))
                    path.addLine(to: CGPoint(x: top + lean * size.height + 70, y: size.height * 0.75))
                    path.addLine(to: CGPoint(x: top + lean * size.height - 70, y: size.height * 0.75))
                    path.closeSubpath()
                    context.fill(path, with: .linearGradient(Gradient(colors: [.white.opacity(0.07), .clear]),
                                                             startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.75)))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A button with a body to it: a lit face over a darker lip, which it sinks onto when pressed.
struct Chunky: ButtonStyle {
    var color = Color.teal
    var isRound = false
    func makeBody(configuration: Configuration) -> some View { Face(style: self, configuration: configuration) }

    /// What can not be pressed yet is not lit: grey, and flat on its lip.
    private struct Face: View {
        let style: Chunky, configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: style.isRound ? 100 : 14), down = configuration.isPressed
            let color = isEnabled ? style.color : Color(red: 0.2, green: 0.24, blue: 0.3)
            configuration.label
                .opacity(isEnabled ? 1 : 0.6)
                .background {
                    shape.fill(LinearGradient(colors: [color.mix(with: .white, by: 0.25), color], startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(.white.opacity(0.35), lineWidth: 1))
                }
                .offset(y: down ? 3 : 0)
                .background { shape.fill(color.mix(with: .black, by: 0.55)).offset(y: 4) }
                .padding(.bottom, 4)
                .animation(.easeOut(duration: 0.08), value: down)
        }
    }
}

extension View {
    /// Makes a page of the game out of a list: the backdrop behind it, its name on a brass plate above, and a round
    /// button to put it away, in place of the system's bar.
    func board(_ title: LocalizedStringKey, close: @escaping () -> Void) -> some View {
        scrollContentBackground(.hidden)
            .background { Backdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                ZStack {
                    Text(title)
                        .font(.title2.weight(.black))
                        .foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
                        .padding(.horizontal, 30).padding(.vertical, 8)
                        .background {
                            Capsule().fill(LinearGradient(colors: [Board.gold, Board.brass], startPoint: .top, endPoint: .bottom))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1.5))
                                .background { Capsule().fill(Color(red: 0.3, green: 0.18, blue: 0.04)).offset(y: 4) }
                        }
                        .accessibilityAddTraits(.isHeader)
                    HStack {
                        Spacer()
                        Button(action: close) {
                            Image(systemName: "xmark").font(.system(size: 17, weight: .black)).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(Chunky(color: Color(red: 0.85, green: 0.25, blue: 0.2), isRound: true))
                        .accessibilityLabel("닫기")
                    }
                }
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 10)
                .background {
                    LinearGradient(colors: [Board.deep.opacity(0.95), Board.deep.opacity(0)], startPoint: .center, endPoint: .bottom)
                        .ignoresSafeArea()
                }
            }
            .headerProminence(.increased)
            .fontDesign(.rounded)
    }
}

/// A page gone into from a board: the same backdrop and brass plate, with a button to go back in place of the
/// system's bar, and room at the right for one thing of the page's own.
private struct Page<Trailing: View>: ViewModifier {
    let title: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { Backdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .fontDesign(.rounded)
            .safeAreaInset(edge: .top, spacing: 0) {
                ZStack {
                    Text(title)
                        .font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
                        .padding(.horizontal, 24).padding(.vertical, 8)
                        .background {
                            Capsule().fill(LinearGradient(colors: [Board.gold, Board.brass], startPoint: .top, endPoint: .bottom))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1.5))
                                .background { Capsule().fill(Color(red: 0.3, green: 0.18, blue: 0.04)).offset(y: 4) }
                        }
                        .padding(.horizontal, 60)
                        .accessibilityAddTraits(.isHeader)
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "arrow.left").font(.system(size: 17, weight: .black)).foregroundStyle(.white).frame(width: 44, height: 44)
                        }
                        .buttonStyle(Chunky(color: Color(red: 0.1, green: 0.42, blue: 0.5), isRound: true))
                        .accessibilityLabel("뒤로")
                        Spacer()
                        trailing
                    }
                }
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 10)
                .background {
                    LinearGradient(colors: [Board.deep.opacity(0.95), Board.deep.opacity(0)], startPoint: .center, endPoint: .bottom).ignoresSafeArea()
                }
            }
    }
}

extension View {
    func page(_ title: String) -> some View { modifier(Page(title: title) { EmptyView() }) }
    func page(_ title: String, @ViewBuilder trailing: () -> some View) -> some View { modifier(Page(title: title, trailing: trailing)) }
}

/// A setting turned up and down a notch at a time, with a button at each end and a lit bar between: the game's
/// own, where the system would put a slider.
struct Notches: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var low = "", high = ""

    var body: some View {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                turn("minus", by: -step)
                GeometryReader { space in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.45))
                        Capsule().fill(LinearGradient(colors: [Board.gold, Board.brass], startPoint: .top, endPoint: .bottom))
                            .frame(width: max(14, space.size.width * share))
                        Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                    }
                }
                .frame(height: 14)
                turn("plus", by: step)
            }
            if !low.isEmpty || !high.isEmpty {
                HStack {
                    Text(low)
                    Spacer()
                    Text(high)
                }
                .font(.body).foregroundStyle(.secondary).padding(.horizontal, 56)
            }
        }
        .animation(.snappy, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityValue("\(Int((share * 100).rounded()))%")
        .accessibilityAdjustableAction { value = min(range.upperBound, max(range.lowerBound, value + ($0 == .increment ? step : -step))) }
    }

    private func turn(_ symbol: String, by change: Double) -> some View {
        let next = min(range.upperBound, max(range.lowerBound, ((value + change) / step).rounded() * step))
        return Button { value = next } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .black)).foregroundStyle(.white).frame(width: 44, height: 40)
        }
        .buttonStyle(Chunky(color: Color(red: 0.1, green: 0.42, blue: 0.5)))
        .disabled(abs(next - value) < 1e-9)
        .opacity(abs(next - value) < 1e-9 ? 0.4 : 1)
    }
}

/// A switch of the game's own: a lever that sits to one side, lit when it is on.
struct Lever: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 0)
            Button { withAnimation(.snappy) { configuration.isOn.toggle() } } label: {
                Text(configuration.isOn ? "켬" : "끔").font(.body.weight(.black)).foregroundStyle(.white).frame(width: 64, height: 38)
            }
            .buttonStyle(Chunky(color: configuration.isOn ? Color(red: 0.1, green: 0.5, blue: 0.55) : Color(red: 0.22, green: 0.26, blue: 0.32), isRound: true))
        }
    }
}
