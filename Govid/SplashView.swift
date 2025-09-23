import SwiftUI

struct SplashView: View {
    @State private var goToGame = false
    @State private var blink = false
    @State private var fadeOut = false
    
    var body: some View {
        ZStack {
            // 🌈 Background gradient that fades out
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.47, blue: 1.00),
                    Color(red: 0.01, green: 0.82, blue: 0.70)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .opacity(fadeOut ? 0 : 1) // 👈 fade effect
            
            if goToGame {
                MainView()
                    .transition(.move(edge: .bottom).combined(with: .opacity)) // slide + fade
            } else {
                VStack(spacing: 24) {
                    LogoFlipView(size: 200)

                    Text("Govid")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .opacity(0.95)

                    Text("Powered by Cnidaria")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))

                    Text("Tap to continue")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .opacity(blink ? 0.25 : 1)
                        .onAppear {
                            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                                blink.toggle()
                            }
                        }
                }
                .padding(.horizontal, 24)
                .onTapGesture {
                    triggerTransition()
                }
                .onAppear {
                    // auto-advance after 2.22s
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.22) {
                        triggerTransition()
                    }
                }
            }
        }
    }
    
    // 🔥 Unified transition trigger
    private func triggerTransition() {
        withAnimation(.easeInOut(duration: 0.6)) {
            fadeOut = true
            goToGame = true
        }
    }
}
