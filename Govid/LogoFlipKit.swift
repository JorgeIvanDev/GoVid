import SwiftUI

struct LogoFlipView: View {
    @State private var flip = false
    var size: CGFloat
    
    var body: some View {
        Image("CnidariaLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .rotation3DEffect(
                .degrees(flip ? 180 : 0),
                axis: (x: 1, y: 0, z: 0) // 👈 flips top ↔ bottom
            )
            .onAppear {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    flip.toggle()
                }
            }
    }
}
