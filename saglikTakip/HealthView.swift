import SwiftUI
import Charts
import UserNotifications
import Firebase
import FirebaseFirestore
import FirebaseFirestoreSwift



// MARK: - HealthView (All-in-one file)
struct HealthView: View {
    @StateObject private var healthStore = HealthStore()
    // Firebase ile ilgili
     @StateObject private var authVM = AuthViewModel()
     private let firestore = FirestoreManager()

    // 💤 Hareketsizlik takibi (app aktifken)
    @State private var inactivityMinutesThreshold: Int = 60
    @State private var inactivityTimer: Timer? = nil
    @State private var lastStepSnapshot: Int = 0
    @State private var lastActivityTimestamp: Date = Date()  // ✅ sadece burada olacak


    // Günlük hedef (adım)
    let dailyGoal: Double = 10_000

    // Manuel uyku giriş state'leri
    @State private var sleepStart = Date()
    @State private var sleepEnd = Date()
    @State private var manualSleepDuration: TimeInterval? = nil

    // Gün seçimi
    @State private var selectedDayIndex = 0
    private let daysOfWeek = ["Pazartesi","Salı","Çarşamba","Perşembe","Cuma","Cumartesi","Pazar"]

    // Uyku kalitesi (0 = Kötü, 1 = Orta, 2 = İyi)
    @State private var selectedQuality = 2
    private let sleepQualities = ["Kötü","Orta","İyi"]

    // UI durumları
    @State private var showHaptics = true
    @State private var showLegends = true
    // 🔔 Bildirim ayarları
       @State private var notificationsAuthorized: Bool = false
       @State private var goalReminderEnabled: Bool = true
       @State private var inactivityReminderEnabled: Bool = true
       @State private var dailyReminderTime: Date = {
           var comps = DateComponents()
           comps.hour = 20; comps.minute = 0
           return Calendar.current.date(from: comps) ?? Date()
       }()

    var body: some View {
        NavigationView {
            ZStack {
                // MARK: Background
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.purple.opacity(0.30),
                        Color.blue.opacity(0.20),
                        Color.indigo.opacity(0.15)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        
                        // MARK: Header
                        HeaderTitleView(title: "Sağlık Takip 🚀", subtitle: todayString())
                            .padding(.horizontal)
                        
                        // MARK: Progress / Steps Circle
                        StepCardView(
                            stepsToday: healthStore.stepsToday,
                            goal: dailyGoal
                        )
                        .cardifyGradientBorder()
                        .padding(.horizontal)
                        
                        // MARK: Distance & Energy
                        DistanceEnergyCardView(
                            distanceKm: healthStore.distanceTodayKm,
                            energyKcal: healthStore.activeEnergyTodayKcal,
                            waterML: healthStore.waterTodayML,
                            bmi: healthStore.bmi,
                            weightKg: healthStore.weightKg,
                            systolic: healthStore.bloodPressureSystolic,
                            diastolic: healthStore.bloodPressureDiastolic
                        )
                        .cardifyGradientBorder()
                        .padding(.horizontal)

                        
                        // MARK: Heart Rate
                        HeartRateCardView(heartRate: healthStore.heartRate)
                            .cardifyGradientBorder()
                            .padding(.horizontal)
                        
                        // MARK: Sleep Input
                        SleepInputCardView(
                            daysOfWeek: daysOfWeek,
                            sleepQualities: sleepQualities,
                            selectedDayIndex: $selectedDayIndex,
                            selectedQuality: $selectedQuality,
                            sleepStart: $sleepStart,
                            sleepEnd: $sleepEnd,
                            onSave: { day, duration, quality in
                                manualSleepDuration = duration
                                healthStore.setManualSleep(for: day, duration: duration, quality: quality)
                                if showHaptics { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
                            }
                        )
                        .cardifyGradientBorder()
                        .padding(.horizontal)
                        
                        // MARK: Sleep Chart
                        if !healthStore.weeklySleep.isEmpty {
                            SleepChartCardView(
                                weeklySleep: healthStore.weeklySleep,
                                sleepQuality: healthStore.sleepQuality,
                                showLegends: $showLegends
                            )
                            .cardifyGradientBorder()
                            .padding(.horizontal)
                        } else {
                            LoadingCardView(text: "Uyku verisi yükleniyor...", tint: .purple)
                                .padding(.horizontal)
                        }
                        
                        // MARK: Weekly Steps Chart
                        if !healthStore.weeklySteps.isEmpty {
                            StepsChartCardView(weeklySteps: healthStore.weeklySteps, showLegends: $showLegends)
                                .cardifyGradientBorder()
                                .padding(.horizontal)
                        } else {
                            LoadingCardView(text: "Adım verisi yükleniyor...", tint: .blue)
                                .padding(.horizontal)
                        }
                        
                        // MARK: Controls / Errors
                        ControlCardView(
                            isAuthorized: healthStore.isAuthorized,
                            lastError: healthStore.lastError,
                            onRequestAuth: { healthStore.requestAuthorization() },
                            onRefresh: {
                                healthStore.fetchStepsForToday()
                                healthStore.fetchWeeklySteps()
                                healthStore.fetchLatestHeartRate()
                                healthStore.fetchWeeklySleep()
                                healthStore.fetchTodayDistance()
                                healthStore.fetchTodayActiveEnergy()
                                if showHaptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                            },
                            toggleHaptics: $showHaptics,
                            toggleLegends: $showLegends
                        )
                        .cardifyGradientBorder()
                        .padding(.horizontal)
                        
                        Spacer(minLength: 40)
                    }
                    .padding(.vertical, 16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Sağlık Takip")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            showHaptics.toggle()
                        } label: {
                            Label(showHaptics ? "Haptikleri Kapat" : "Haptikleri Aç", systemImage: "dot.radiowaves.left.and.right")
                        }
                        Button {
                            showLegends.toggle()
                        } label: {
                            Label(showLegends ? "Lejandları Gizle" : "Lejandları Göster", systemImage: "list.bullet.rectangle")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .imageScale(.large)
                    }
                }
            }
            .onAppear {
                healthStore.requestAuthorization()
                healthStore.fetchTodayDistance()
                healthStore.fetchTodayActiveEnergy()
                
                // Firebase’den verileri çek
                if let userID = authVM.user?.uid {
                    firestore.fetchHealthData(for: userID) { data in
                        guard let data = data else { return }
                        DispatchQueue.main.async {
                            healthStore.manualSleepDuration = data.sleepHours
                            healthStore.stepsToday = data.stepsToday
                            healthStore.weeklySleep = data.weeklySleep
                            healthStore.sleepQuality = data.sleepQuality
                        }
                    }
                }

                // Firebase’e verileri kaydet (değişiklikleri dinle)
                .onChange(of: healthStore.stepsToday) { newSteps in
                    if let userID = authVM.user?.uid {
                        firestore.saveSteps(for: userID, steps: newSteps)
                    }
                }

                .onChange(of: manualSleepDuration) { newDuration in
                    guard let duration = newDuration, let userID = authVM.user?.uid else { return }
                    firestore.saveSleep(for: userID, duration: duration, quality: selectedQuality, dayIndex: selectedDayIndex)
                }

            }
        }
        
    }

    private func todayString() -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "tr_TR")
        df.dateFormat = "d MMMM yyyy, EEEE"
        return df.string(from: Date()).capitalized
    }
}

// MARK: - Header
struct HeaderTitleView: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    Text(subtitle)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Step Progress Card
struct StepCardView: View {
    let stepsToday: Int
    let goal: Double

    private var progress: Double {
        min(Double(stepsToday) / goal, 1.0)
    }

    var body: some View {
        VStack(alignment: .center, spacing: 16) {
            SectionHeader(title: "Bugün", icon: "shoeprints.fill", tint: .green)

            ZStack {
                Circle()
                    .strokeBorder(.gray.opacity(0.15), lineWidth: 24)
                    .frame(width: 220, height: 220)

                Circle()
                    .trim(from: 0, to: progress == 0 ? 0.01 : progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                Color.green, Color.blue, Color.purple, Color.green
                            ]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 24, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.9), value: stepsToday)
                    .frame(width: 220, height: 220)

                VStack(spacing: 2) {
                    Text("\(stepsToday)")
                        .font(.system(size: 54, weight: .heavy, design: .rounded))
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .shadow(radius: 1)
                    Text("adım")
                        .foregroundStyle(.secondary)
                        .font(.headline)
                        .bold()
                }
            }

            HStack(spacing: 22) {
                SmallStatPill(title: "Hedef", value: "\(Int(goal))")
                SmallStatPill(title: "Kalan", value: "\(max(Int(goal) - stepsToday, 0))")
                SmallStatPill(title: "Tamamlandı", value: "\(Int(progress*100))%")
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - Distance, Energy & Extra Health
struct DistanceEnergyCardView: View {
    let distanceKm: Double
    let energyKcal: Double
    let waterML: Double
    let bmi: Double
    let weightKg: Double
    let systolic: Double
    let diastolic: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Sağlık Verileri", icon: "heart.circle.fill", tint: .blue)

            // 1. Satır: Mesafe & Kalori
            HStack(spacing: 16) {
                StatTile(
                    title: "Mesafe",
                    value: String(format: "%.2f km", max(distanceKm, 0)),
                    icon: "location.fill",
                    gradient: Gradient(colors: [.blue.opacity(0.7), .cyan.opacity(0.7)])
                )
                StatTile(
                    title: "Kalori",
                    value: String(format: "%.0f kcal", max(energyKcal, 0)),
                    icon: "flame.fill",
                    gradient: Gradient(colors: [.orange, .pink.opacity(0.8)])
                )
            }

            // 2. Satır: Su & Kilo
            HStack(spacing: 16) {
                StatTile(
                    title: "Su",
                    value: "\(Int(waterML)) ml",
                    icon: "drop.fill",
                    gradient: Gradient(colors: [.teal, .blue.opacity(0.7)])
                )
                StatTile(
                    title: "Kilo",
                    value: String(format: "%.1f kg", weightKg),
                    icon: "scalemass.fill",
                    gradient: Gradient(colors: [.purple, .pink.opacity(0.7)])
                )
            }

            // 3. Satır: BMI & Tansiyon
            HStack(spacing: 16) {
                StatTile(
                    title: "BMI",
                    value: String(format: "%.1f", bmi),
                    icon: "figure.arms.open",
                    gradient: Gradient(colors: [.green.opacity(0.8), .mint])
                )
                StatTile(
                    title: "Tansiyon",
                    value: "\(Int(systolic))/\(Int(diastolic))",
                    icon: "heart.text.square.fill",
                    gradient: Gradient(colors: [.red.opacity(0.8), .orange.opacity(0.8)])
                )
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}


// MARK: - Heart Rate
struct HeartRateCardView: View {
    let heartRate: Double

    @State private var pulsate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Kalp Atış Hızı", icon: "heart.fill", tint: .red)

            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [.red.opacity(0.25), .pink.opacity(0.25)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 68, height: 68)
                        .scaleEffect(pulsate ? 1.08 : 1.0)
                        .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulsate)

                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.red)
                }

                if heartRate > 0 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(heartRate)) bpm")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("Son ölçüm")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Henüz veri yok")
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
        }
        .onAppear { pulsate = true }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - Sleep Input
struct SleepInputCardView: View {
    let daysOfWeek: [String]
    let sleepQualities: [String]

    @Binding var selectedDayIndex: Int
    @Binding var selectedQuality: Int
    @Binding var sleepStart: Date
    @Binding var sleepEnd: Date

    var onSave: (_ day: Int, _ duration: TimeInterval, _ quality: Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Uyku Saatini Gir", icon: "bed.double.fill", tint: .purple)

            VStack(spacing: 12) {
                LabeledContent("Gün Seç") {
                    Picker("", selection: $selectedDayIndex) {
                        ForEach(0..<daysOfWeek.count, id: \.self) { idx in
                            Text(daysOfWeek[idx]).tag(idx)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                }

                LabeledContent("Uyku Kalitesi") {
                    Picker("", selection: $selectedQuality) {
                        ForEach(0..<sleepQualities.count, id: \.self) { idx in
                            Text(sleepQualities[idx]).tag(idx)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: .infinity)
                }

                LabeledContent("Uyuma") {
                    DatePicker("", selection: $sleepStart, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }

                LabeledContent("Uyanma") {
                    DatePicker("", selection: $sleepEnd, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }

                Button {
                    guard sleepEnd > sleepStart else { return }
                    let duration = sleepEnd.timeIntervalSince(sleepStart)
                    onSave(selectedDayIndex, duration, selectedQuality)
                } label: {
                    Label("Kaydet", systemImage: "square.and.arrow.down.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.large)
            }

            if let duration = durationIfValid {
                let h = Int(duration / 3600)
                let m = Int((duration.truncatingRemainder(dividingBy: 3600))/60)
                HStack(spacing: 8) {
                    Image(systemName: "clock.badge.checkmark")
                    Text("\(daysOfWeek[selectedDayIndex]) için: \(h) saat \(m) dk (\(sleepQualities[selectedQuality]))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .animation(.easeInOut, value: selectedDayIndex)
        .animation(.easeInOut, value: selectedQuality)
        .animation(.easeInOut, value: sleepStart)
        .animation(.easeInOut, value: sleepEnd)
    }

    private var durationIfValid: TimeInterval? {
        guard sleepEnd > sleepStart else { return nil }
        return sleepEnd.timeIntervalSince(sleepStart)
    }
}

// MARK: - Sleep Chart
struct SleepChartCardView: View {
    let weeklySleep: [TimeInterval]   // saniye
    let sleepQuality: [Int]           // 0 kötü, 1 orta, 2 iyi
    @Binding var showLegends: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Haftalık Uyku Süresi", icon: "moon.zzz.fill", tint: .purple)

            Chart {
                ForEach(0..<weeklySleep.count, id: \.self) { idx in
                    let hours = weeklySleep[idx] / 3600.0
                    BarMark(
                        x: .value("Gün", dayName(at: idx)),
                        y: .value("Saat", hours)
                    )
                    .cornerRadius(6)
                    .foregroundStyle(gradientForQuality(sleepQuality[safe: idx] ?? 1))

                    // Bar üstünde değer etiketi
                    .annotation(position: .top, alignment: .center) {
                        if hours > 0 {
                            Text(String(format: "%.1f", hours))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(height: 220)
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .chartXAxisLabel("Günler", alignment: .center)
            .chartYAxisLabel("Saat", alignment: .center)
            .animation(.easeOut(duration: 0.8), value: weeklySleep)

            if showLegends {
                HStack(spacing: 10) {
                    LegendDot(color: .red, label: "Kötü")
                    LegendDot(color: .yellow, label: "Orta")
                    LegendDot(color: .green, label: "İyi")
                }
                .padding(.top, 6)
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    private func dayName(at index: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "EEE"
        let cal = Calendar.current
        guard let date = cal.date(byAdding: .day, value: -(6 - index), to: Date()) else { return "" }
        return formatter.string(from: date).capitalized
    }

    private func gradientForQuality(_ quality: Int) -> LinearGradient {
        switch quality {
        case 2:
            return LinearGradient(colors: [.green, .green.opacity(0.65)], startPoint: .top, endPoint: .bottom)
        case 1:
            return LinearGradient(colors: [.yellow, .orange.opacity(0.85)], startPoint: .top, endPoint: .bottom)
        case 0:
            return LinearGradient(colors: [.red, .orange.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        default:
            return LinearGradient(colors: [.gray.opacity(0.6), .gray.opacity(0.3)], startPoint: .top, endPoint: .bottom)
        }
    }
}

// MARK: - Weekly Steps Chart
struct StepsChartCardView: View {
    let weeklySteps: [Int]
    @Binding var showLegends: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Haftalık Adım Sayısı", icon: "figure.walk", tint: .blue)

            Chart {
                ForEach(0..<weeklySteps.count, id: \.self) { idx in
                    BarMark(
                        x: .value("Gün", dayName(at: idx)),
                        y: .value("Adım", weeklySteps[idx])
                    )
                    .foregroundStyle(LinearGradient(colors: [.blue, .green], startPoint: .top, endPoint: .bottom))
                    .cornerRadius(6)
                    .accessibilityLabel(dayName(at: idx))
                    .accessibilityValue("\(weeklySteps[idx]) adım")
                    .annotation(position: .top) {
                        if weeklySteps[idx] > 0 {
                            Text("\(weeklySteps[idx])")
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(height: 220)
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.9), value: weeklySteps)

            if showLegends {
                HStack(spacing: 10) {
                    LegendDot(color: .blue, label: "Düşük")
                    LegendDot(color: .green, label: "Yüksek")
                }
                .padding(.top, 6)
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    private func dayName(at index: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "EEE"
        let cal = Calendar.current
        guard let date = cal.date(byAdding: .day, value: -(6 - index), to: Date()) else { return "" }
        return formatter.string(from: date).capitalized
    }
}

// MARK: - Control / Error Card
struct ControlCardView: View {
    let isAuthorized: Bool
    let lastError: Error?

    var onRequestAuth: () -> Void
    var onRefresh: () -> Void

    @Binding var toggleHaptics: Bool
    @Binding var toggleLegends: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Kontroller", icon: "gearshape.fill", tint: .gray)

            if !isAuthorized {
                Text("Uygulamanın Health verilerine erişmesine izin ver.")
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.red)
                    .font(.subheadline)
                    .padding(.vertical, 4)

                Button {
                    onRequestAuth()
                } label: {
                    Label("İzin İste", systemImage: "hand.raised.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.large)
            } else {
                HStack(spacing: 12) {
                    Button {
                        onRefresh()
                    } label: {
                        Label("Veriyi Yenile", systemImage: "arrow.clockwise.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.large)
                }

                Toggle(isOn: $toggleHaptics) {
                    Label("Haptik Geri Bildirim", systemImage: "dot.radiowaves.left.and.right")
                }
                .toggleStyle(SwitchToggleStyle(tint: .purple))

                Toggle(isOn: $toggleLegends) {
                    Label("Grafik Lejandları", systemImage: "list.bullet.rectangle")
                }
                .toggleStyle(SwitchToggleStyle(tint: .blue))
            }

            if let error = lastError {
                Divider().padding(.vertical, 4)
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text("Hata: \(error.localizedDescription)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - Small Helpers / UI

struct SectionHeader: View {
    let title: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 8)
                .fill(tint.opacity(0.25))
                .frame(width: 32, height: 32)
                .overlay(
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                )
            Text(title)
                .font(.headline)
            Spacer()
        }
        .padding(.bottom, 2)
    }
}

struct SmallStatPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(.thinMaterial)
        )
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let icon: String
    let gradient: Gradient

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(gradient: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 56, height: 56)
                    .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)

                Image(systemName: icon)
                    .foregroundStyle(.white)
                    .font(.system(size: 22, weight: .bold))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
            }
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.thinMaterial)
        )
    }
}

struct LoadingCardView: View {
    let text: String
    let tint: Color

    var body: some View {
        VStack(spacing: 12) {
            ProgressView(text)
                .progressViewStyle(CircularProgressViewStyle(tint: tint))
                .font(.headline)
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}

struct LegendDot: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(6)
        .background(
            Capsule()
                .fill(.thinMaterial)
        )
    }
}

// MARK: - Modifiers
extension View {
    /// Gradient border + subtle shadow
    func cardifyGradientBorder() -> some View {
        self
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 6)
    }
}

// MARK: - Safe Indexing
extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - 🔔 Bildirim Fonksiyonları (HealthView içinde olmalı)
extension HealthView {
    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { success, error in
            if let error = error {
                print("Bildirim izni hatası: \(error.localizedDescription)")
            } else {
                print("Bildirim izni verildi: \(success)")
                DispatchQueue.main.async {
                    notificationsAuthorized = success
                }
            }
        }
    }

    private func scheduleDailyGoalReminder(hour: Int = 20, minute: Int = 0) {
        let content = UNMutableNotificationContent()
        content.title = "Adım Hedefi"
        content.body = "Bugünkü adım hedefini tamamladın mı? 🚶‍♂️"
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: "dailyGoalReminder", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private func startInactivityMonitoring(thresholdMinutes: Int = 60) {
        inactivityTimer?.invalidate()
        inactivityTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            let now = Date()
            let diff = Calendar.current.dateComponents([.minute], from: lastActivityTimestamp, to: now).minute ?? 0
            if diff >= thresholdMinutes {
                sendInactivityNotification()
                lastActivityTimestamp = Date() // reset
            }
        }
    }

    private func sendInactivityNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Hareketsiz Kaldın"
        content.body = "Hadi biraz hareket et! 💪"
        content.sound = .default

        let request = UNNotificationRequest(identifier: "inactivityReminder", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

