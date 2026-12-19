import SwiftUI

@main
struct EgingLabWatchApp: App {
    @State private var reel = WristReel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ReelFace(reel: reel)
                .onAppear { reel.start() }
                // Turning the wrist away only dims the app. Leaving it ends the winding.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { reel.start() } else if phase == .background { reel.stop() }
                }
        }
    }
}

/// Little to see, since the eyes are on the phone: a handle that follows the hand, to show that it is read.
struct ReelFace: View {
    let reel: WristReel

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color(white: 0.16))
                Circle().strokeBorder(.white.opacity(0.35), lineWidth: 2)
                Capsule()
                    .fill(Color(white: 0.75))
                    .frame(width: 46, height: 9)
                    .offset(x: 21)
                    .rotationEffect(.degrees(reel.turns * 360))
                Circle()
                    .fill(.cyan)
                    .frame(width: 24, height: 24)
                    .offset(x: 42)
                    .rotationEffect(.degrees(reel.turns * 360))
            }
            .frame(width: 112, height: 112)
            .animation(.linear(duration: 0.05), value: reel.turns)
            .accessibilityHidden(true)
            Text(reel.isNearPhone ? "릴 손잡이를 쥔 듯 돌리세요" : "아이폰을 가까이 두세요")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
