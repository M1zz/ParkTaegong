import LeeoKit
import StoreKit
import SwiftUI
import UIKit

/// A catch to show to friends: its photograph, taken as it was held up, with what it was and where.
struct Brag: Identifiable {
    let entry: CatchLog.Entry
    var photo: UIImage?
    var id: UUID { entry.id }

    /// The picture that is sent, 1080 by 1920.
    @MainActor var picture: UIImage {
        let renderer = ImageRenderer(content: BragCard(brag: self).frame(width: 360, height: 640))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage ?? photo ?? UIImage()
    }

    var words: String {
        String(format: "%1$@ %2$.2fkg 잡았어요! — 박태공".localized, entry.species.name.localized, entry.weightKg)
    }
}

private struct BragCard: View {
    let brag: Brag

    var body: some View {
        let entry = brag.entry, size = entry.species.size(of: entry.weightKg)
        ZStack(alignment: .bottom) {
            if let photo = brag.photo {
                Color.clear.overlay { Image(uiImage: photo).resizable().scaledToFill() }.clipped()
            } else {
                (entry.light ?? .dusk).water
                SquidPicture(species: entry.species, size: entry.species.sizes[entry.species.sizes.count - 1], found: true)
                    .padding(.horizontal, 34)
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 10)
                    .frame(maxHeight: .infinity)
                    .padding(.bottom, 110)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom).frame(height: 230)
            VStack(alignment: .leading, spacing: 6) {
                if entry.blind == true {
                    Label("손끝으로 낚음", systemImage: "hand.raised.fingers.spread.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.byFeel)
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(entry.weightKg.kilos)
                        .font(.system(size: 42, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
                        .fixedSize()
                    Text("\(entry.species.name.localized) · \(size.name.localized)")
                        .font(.system(size: 18, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(([entry.individual.summary] + entry.individual.marks.map { $0.rawValue.localized }).joined(separator: " · "))
                    .font(.system(size: 15, weight: .semibold))
                HStack {
                    Text("\(entry.date.formatted(date: .abbreviated, time: .omitted)) · \(entry.place.map { $0.name.localized + " " } ?? "")\(entry.hour)")
                    Spacer()
                    Label("박태공", systemImage: "figure.fishing").fontWeight(.bold)
                }
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            .padding(22)
        }
        .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Sends a catch to a friend, and once it is sent asks for a little help to go on making this.
    func bragging(_ brag: Binding<Brag?>) -> some View { modifier(Bragging(brag: brag)) }
}

private struct Bragging: ViewModifier {
    @Binding var brag: Brag?
    // The share sheet may be gone before it says whether anything was sent, or after.
    @State private var sent = false
    @State private var gone = false
    @State private var asks = false

    func body(content: Content) -> some View {
        content
            .sheet(item: $brag, onDismiss: {
                gone = true
                ask()
            }) { brag in
                ShareSheet(items: [brag.picture, brag.words]) { done in
                    sent = done
                    self.brag = nil
                    ask()
                }
                .onAppear { (sent, gone) = (false, false) }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
            }
            .sheet(isPresented: $asks) { SupportSheet() }
            #if DEBUG
            .onAppear { asks = UserDefaults.standard.string(forKey: "scene") == "support" }
            #endif
    }

    /// Only after it really went, and never to someone who has already helped.
    private func ask() {
        guard sent, gone, !Plans.shared.tipJar.hasTipped else { return }
        sent = false
        asks = true
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let finished: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, done, _, _ in finished(done) }
        return sheet
    }

    func updateUIViewController(_ sheet: UIActivityViewController, context: Context) {}
}

/// Who made this and why, and how to help. It asks once for each catch shared, and opens nothing in the game.
struct SupportSheet: View {
    @ObservedObject private var tips = Plans.shared.tipJar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    /// Thanked once a tip goes through while this is up.
    private var thanked: Bool { tips.justTipped }

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: thanked ? "heart.fill" : "heart")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.teal)
                .padding(.top, 34)
            Text(thanked ? "응원 고맙습니다" : "아내의 낚시를 위해 만든 앱이에요")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text(thanked ? "보내 주신 마음으로 더 좋은 바다를 만들게요."
                 : "낚시를 좋아하는 아내를 위해, 혼자 박태공을 만들고 있습니다. 더 넓은 바다와 더 많은 어종을 담을 수 있도록 응원과 후원을 부탁드려요.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !thanked {
                ForEach(tips.products) { product in
                    Button { Task { await tips.purchase(product) { try await purchase($0) } } } label: {
                        HStack {
                            Text(product.displayName)
                            Spacer()
                            Text(product.displayPrice).monospacedDigit()
                        }
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.teal.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .transition(.leeoBlur)
                }
            }
            Button(thanked ? "닫기" : "다음에 할게요") { dismiss() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .animation(.easeOut(duration: 0.35), value: tips.products.isEmpty)
        .leeoBurst(trigger: thanked ? 1 : 0, color: .teal)
        .task { await tips.loadProducts() }
        .presentationDetents([.fraction(0.72), .large])
        .presentationBackground(Color(white: 0.11))
        .preferredColorScheme(.dark)
    }
}
