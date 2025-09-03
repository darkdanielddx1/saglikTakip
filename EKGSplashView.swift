import SwiftUI

struct SplashView: View {
    @State private var wavePhase: CGFloat = 0
    @State private var showHealthView = false
    @State private var heartScale: CGFloat = 1.0
    @State private var lightOffset: CGFloat = -150
    
    var body: some View {
        ZStack {
            if showHealthView {
                HealthView() // Ana ekran
            } else {
                LinearGradient(gradient: Gradient(colors: [Color.white, Color.white.opacity(0.95)]),
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                
                VStack(spacing: 40) {
                    Spacer()
                    
                    // EKG Dalga Animasyonu
                    ZStack {
                        EKGWave(phase: wavePhase)
                            .stroke(
                                LinearGradient(gradient: Gradient(colors: [.green, .blue, .purple]),
                                               startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                            )
                            .frame(height: 100)
                            .overlay(
                                Rectangle()
                                    .fill(Color.white.opacity(0.8))
                                    .frame(width: 60, height: 4)
                                    .blur(radius: 6)
                                    .offset(x: lightOffset)
                            )
                            .padding(.horizontal, 16)
                    }
                    
                    // Kalp ve Başlık
                    VStack(spacing: 16) {
                        Image(systemName: "heart.fill")
                            .resizable()
                            .foregroundColor(.red)
                            .frame(width: 60, height: 60)
                            .scaleEffect(heartScale)
                            .shadow(color: .red.opacity(0.8), radius: 10)
                        
                        Text("Sağlık Takip")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.gray)
                            .shadow(radius: 10)
                            .opacity(0.9)
                    }
                    
                    Spacer()
                }
                .onAppear {
                    startAnimations()
                }
            }
        }
    }
    
    func startAnimations() {
        // EKG dalgası hareketi
        withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
            wavePhase = .pi * 2
        }
        
        // Parlak ışık efekti
        withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
            lightOffset = 200
        }
        
        // Kalp ritmi
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            heartScale = 1.3
        }
        
        // 2.5 saniye sonra HealthView aç
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation(.easeInOut) {
                showHealthView = true
            }
        }
    }
}

struct EKGWave: Shape {
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        
        // Dalga patterni: düz çizgi -> spike -> geri dönüş -> düz çizgi
        path.move(to: CGPoint(x: 0, y: midY))
        let width = rect.width
        
        for x in stride(from: 0, to: width, by: 4) {
            let relativeX = x / width
            let adjustedX = relativeX * 4 * .pi + phase
            
            var yOffset: CGFloat = 0
            if relativeX > 0.2 && relativeX < 0.3 {
                yOffset = -50 * sin(adjustedX * 3) // Spike kısmı
            } else {
                yOffset = sin(adjustedX) * 8 // Hafif titreşim
            }
            
            path.addLine(to: CGPoint(x: x, y: midY + yOffset))
        }
        
        return path
    }
}

struct SplashView_Previews: PreviewProvider {
    static var previews: some View {
        SplashView()
    }
}

