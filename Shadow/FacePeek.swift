import SwiftUI

/// Hold a face to see it large, like a profile picture on Instagram. It stays open until you tap.
@Observable final class FacePeek {
    struct Face {
        let image: UIImage
        let name: String
        /// The small circle on the screen: the large one grows out of it.
        let from: CGRect
    }
    var face: Face?
}

private struct FaceLayer: ViewModifier {
    @State private var peek = FacePeek()
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .environment(peek)
            .accessibilityHidden(peek.face != nil)
            .overlay { if let face = peek.face { large(face) } }
            .sensoryFeedback(trigger: peek.face == nil) { _, closed in closed ? nil : .impact(weight: .medium) }
    }

    private func large(_ face: FacePeek.Face) -> some View {
        GeometryReader { geo in
            let area = geo.frame(in: .global), side = min(area.width * 0.82, area.height * 0.68)
            let start = CGPoint(x: face.from.midX - area.minX, y: face.from.midY - area.minY)
            let middle = CGPoint(x: area.width / 2, y: area.height / 2)
            ZStack {
                Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(open ? 1 : 0).ignoresSafeArea()
                Image(uiImage: face.image).resizable().scaledToFill()
                    .frame(width: side, height: side).clipShape(.circle)
                    .overlay { Circle().strokeBorder(.white.opacity(0.85), lineWidth: 3) }
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
                    .scaleEffect(open ? 1 : face.from.width / side)
                    .position(open ? middle : start)
                Text(face.name).font(.title2.bold()).foregroundStyle(.white)
                    .position(x: middle.x, y: middle.y + side / 2 + 34).opacity(open ? 1 : 0)
            }
            .contentShape(.rect)
            .onTapGesture(perform: close)
        }
        .onAppear { withAnimation(.spring(duration: 0.38, bounce: 0.22)) { open = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Large picture of \(face.name)").accessibilityAddTraits([.isButton, .isImage, .isModal]).accessibilityHint("Closes the picture")
        .accessibilityAction(.default, close).accessibilityAction(.escape, close)
    }

    private func close() {
        withAnimation(.spring(duration: 0.28, bounce: 0)) { open = false } completion: { peek.face = nil }
    }
}

extension View {
    /// Lets every `RoleBadge` inside open its face over this view.
    func opensFaces() -> some View { modifier(FaceLayer()) }
}
