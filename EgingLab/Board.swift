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
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: isRound ? 100 : 14), down = configuration.isPressed
        configuration.label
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
