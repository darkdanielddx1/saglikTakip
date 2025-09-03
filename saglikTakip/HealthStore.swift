import SwiftUI
import HealthKit
import Combine

final class HealthStore: ObservableObject {
    private let healthStore = HKHealthStore()
    
    // MARK: - Published (Var Olanlar)
    @Published var stepsToday: Int = 0
    @Published var weeklySteps: [Int] = []
    @Published var heartRate: Double = 0.0
    @Published var weeklySleep: [TimeInterval] = [] // Son 7 gün uyku süresi (saniye)
    @Published var isAuthorized: Bool = false
    @Published var lastError: Error?
    
    // Gün index → uyku kalitesi (0 = kötü, 1 = orta, 2 = iyi)
    @Published var sleepQuality: [Int] = Array(repeating: 1, count: 7)

    // Manuel girilen uyku girişleri
    @Published var manualSleepEntries: [Int: TimeInterval] = [:]
    
    // Bugünkü mesafe & kalori
    @Published var distanceTodayKm: Double = 0
    @Published var activeEnergyTodayKcal: Double = 0

    // MARK: - Published (Yeni Eklenenler)
    @Published var waterTodayML: Double = 0                // Bugünkü toplam su (ml)
    @Published var weightKg: Double = 0                    // Son ağırlık (kg)
    @Published var bmi: Double = 0                         // Son BMI
    @Published var bloodPressureSystolic: Double = 0       // mmHg
    @Published var bloodPressureDiastolic: Double = 0      // mmHg
    
    // MARK: - HealthKit Tipleri
    private var stepCountType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .stepCount) }
    private var heartRateType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .heartRate) }
    private var sleepType: HKCategoryType? { HKObjectType.categoryType(forIdentifier: .sleepAnalysis) }
    private var distanceType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning) }
    private var energyType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) }

    // Yeni tipler
    private var waterType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .dietaryWater) }
    private var bodyMassType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .bodyMass) }
    private var bmiType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .bodyMassIndex) }
    private var bpSystolicType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .bloodPressureSystolic) }
    private var bpDiastolicType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .bloodPressureDiastolic) }
    
    private var stepObserverQuery: HKObserverQuery?
    private var heartObserverQuery: HKObserverQuery?
    
    // MARK: - Authorization
    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else {
            DispatchQueue.main.async {
                self.lastError = NSError(domain: "HealthKit", code: 1,
                                         userInfo: [NSLocalizedDescriptionKey: "Health data not available on this device"])
            }
            return
        }
        
        // Okunacak tüm tipleri dahil et (mevcut + yeni)
        let readTypes: Set<HKObjectType> = Set([
            stepCountType,
            heartRateType,
            sleepType,
            distanceType,
            energyType,
            waterType,
            bodyMassType,
            bmiType,
            bpSystolicType,
            bpDiastolicType
        ].compactMap { $0 })
        
        healthStore.requestAuthorization(toShare: nil, read: readTypes) { success, error in
            DispatchQueue.main.async {
                self.isAuthorized = success
                if let err = error { self.lastError = err }
                if success {
                    // Mevcut çekimler
                    self.fetchStepsForToday()
                    self.fetchWeeklySteps()
                    self.fetchLatestHeartRate()
                    self.fetchWeeklySleep()
                    self.fetchTodayDistance()
                    self.fetchTodayActiveEnergy()
                    self.startStepObserver()
                    self.startHeartRateObserver()
                    
                    // Yeni veriler
                    self.fetchTodayWaterIntake()
                    self.fetchLatestWeight()
                    self.fetchLatestBMI()
                    self.fetchLatestBloodPressure()
                }
            }
        }
    }
    
    // MARK: - Steps Today
    func fetchStepsForToday() {
        guard let stepType = stepCountType else { return }
        
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)
        
        let query = HKStatisticsQuery(quantityType: stepType,
                                      quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { [weak self] _, result, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            
            var steps = 0
            if let sum = result?.sumQuantity() {
                steps = Int(sum.doubleValue(for: HKUnit.count()))
            }
            
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 1.0)) {
                    self.stepsToday = steps
                }
            }
        }
        healthStore.execute(query)
    }
    
    // MARK: - Weekly Steps
    func fetchWeeklySteps() {
        guard let stepType = stepCountType else { return }
        let calendar = Calendar.current
        
        var stepsArray: [Int] = Array(repeating: 0, count: 7)
        let group = DispatchGroup()
        
        for dayOffset in 0..<7 {
            group.enter()
            let startDate = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -dayOffset, to: Date())!)
            let endDate = calendar.date(byAdding: .day, value: 1, to: startDate)!
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
            
            let query = HKStatisticsQuery(quantityType: stepType,
                                          quantitySamplePredicate: predicate,
                                          options: .cumulativeSum) { _, result, _ in
                if let sum = result?.sumQuantity() {
                    stepsArray[dayOffset] = Int(sum.doubleValue(for: HKUnit.count()))
                }
                group.leave()
            }
            healthStore.execute(query)
        }
        
        group.notify(queue: .main) {
            withAnimation(.easeOut(duration: 1.0)) {
                self.weeklySteps = stepsArray.reversed()
            }
        }
    }
    
    // MARK: - Heart Rate
    func fetchLatestHeartRate() {
        guard let heartType = heartRateType else { return }
        
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: heartType,
                                  predicate: nil,
                                  limit: 1,
                                  sortDescriptors: [sortDescriptor]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            
            if let sample = samples?.first as? HKQuantitySample {
                let bpm = sample.quantity.doubleValue(for: HKUnit(from: "count/min"))
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 1.0)) {
                        self.heartRate = bpm
                    }
                }
            }
        }
        healthStore.execute(query)
    }
    
    func startHeartRateObserver() {
        guard let heartType = heartRateType else { return }
        let query = HKObserverQuery(sampleType: heartType, predicate: nil) { [weak self] _, completionHandler, error in
            if let error = error {
                DispatchQueue.main.async { self?.lastError = error }
                completionHandler()
                return
            }
            self?.fetchLatestHeartRate()
            completionHandler()
        }
        heartObserverQuery = query
        healthStore.execute(query)
        healthStore.enableBackgroundDelivery(for: heartType, frequency: .immediate) { _, _ in }
    }
    
    // MARK: - Step Observer
    func startStepObserver() {
        guard let sampleType = stepCountType else { return }
        let q = HKObserverQuery(sampleType: sampleType, predicate: nil) { [weak self] _, completionHandler, error in
            if let error = error {
                DispatchQueue.main.async { self?.lastError = error }
                completionHandler()
                return
            }
            self?.fetchStepsForToday()
            completionHandler()
        }
        stepObserverQuery = q
        healthStore.execute(q)
        healthStore.enableBackgroundDelivery(for: sampleType, frequency: .immediate) { _, _ in }
    }
    
    // MARK: - Weekly Sleep
    func fetchWeeklySleep() {
        guard let sleepType = sleepType else { return }
        let calendar = Calendar.current
        let now = Date()
        guard let startDate = calendar.date(byAdding: .day, value: -6, to: now) else { return }
        
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: now, options: .strictStartDate)
        
        let query = HKSampleQuery(sampleType: sleepType,
                                  predicate: predicate,
                                  limit: HKObjectQueryNoLimit,
                                  sortDescriptors: nil) { [weak self] _, results, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            
            var sleepArray: [TimeInterval] = Array(repeating: 0, count: 7)
            
            if let samples = results as? [HKCategorySample] {
                for sample in samples {
                    if #available(iOS 16.0, *) {
                        if sample.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue ||
                           sample.value == HKCategoryValueSleepAnalysis.asleepCore.rawValue ||
                           sample.value == HKCategoryValueSleepAnalysis.asleepREM.rawValue ||
                           sample.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue {
                            
                            let duration = sample.endDate.timeIntervalSince(sample.startDate)
                            let dayOffset = calendar.dateComponents([.day],
                                               from: calendar.startOfDay(for: sample.startDate),
                                               to: calendar.startOfDay(for: now)).day ?? 0
                            if dayOffset >= 0 && dayOffset < 7 {
                                sleepArray[6 - dayOffset] += duration
                            }
                        }
                    } else {
                        if sample.value == HKCategoryValueSleepAnalysis.asleep.rawValue {
                            let duration = sample.endDate.timeIntervalSince(sample.startDate)
                            let dayOffset = calendar.dateComponents([.day],
                                               from: calendar.startOfDay(for: sample.startDate),
                                               to: calendar.startOfDay(for: now)).day ?? 0
                            if dayOffset >= 0 && dayOffset < 7 {
                                sleepArray[6 - dayOffset] += duration
                            }
                        }
                    }
                }
            }
            
            // Manuel girişlerle birleştir
            var merged = sleepArray
            for (day, duration) in self.manualSleepEntries {
                if day >= 0 && day < merged.count {
                    merged[day] = duration
                }
            }
            
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 1.0)) {
                    self.weeklySleep = merged
                }
            }
        }
        healthStore.execute(query)
    }
    
    // MARK: - Manual Sleep Helpers
    func setManualSleep(for dayIndex: Int, duration: TimeInterval, quality: Int = 1) {
        manualSleepEntries[dayIndex] = duration
        if weeklySleep.count < 7 { weeklySleep = Array(repeating: 0, count: 7) }
        if sleepQuality.count < 7 { sleepQuality = Array(repeating: 1, count: 7) }
        
        if dayIndex >= 0 && dayIndex < 7 {
            weeklySleep[dayIndex] = duration
            sleepQuality[dayIndex] = quality
        }
    }
    
    // MARK: - Distance
    func fetchTodayDistance() {
        guard let distanceType = distanceType else { return }
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)
        
        let query = HKStatisticsQuery(quantityType: distanceType,
                                      quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { [weak self] _, result, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            var km: Double = 0
            if let sum = result?.sumQuantity() {
                km = sum.doubleValue(for: .meter()) / 1000.0
            }
            DispatchQueue.main.async {
                self.distanceTodayKm = km
            }
        }
        healthStore.execute(query)
    }
    
    // MARK: - Active Energy
    func fetchTodayActiveEnergy() {
        guard let energyType = energyType else { return }
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)
        
        let query = HKStatisticsQuery(quantityType: energyType,
                                      quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { [weak self] _, result, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            var kcal: Double = 0
            if let sum = result?.sumQuantity() {
                kcal = sum.doubleValue(for: .kilocalorie())
            }
            DispatchQueue.main.async {
                self.activeEnergyTodayKcal = kcal
            }
        }
        healthStore.execute(query)
    }

    // MARK: - NEW: Water Intake (Today)
    func fetchTodayWaterIntake() {
        guard let waterType = waterType else { return }
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)

        let query = HKStatisticsQuery(quantityType: waterType,
                                      quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { [weak self] _, result, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            let ml = result?.sumQuantity()?.doubleValue(for: .literUnit(with: .milli)) ?? 0
            DispatchQueue.main.async {
                self.waterTodayML = ml
            }
        }
        healthStore.execute(query)
    }

    // MARK: - NEW: Latest Weight
    func fetchLatestWeight() {
        guard let weightType = bodyMassType else { return }
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: weightType,
                                  predicate: nil,
                                  limit: 1,
                                  sortDescriptors: [sortDescriptor]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            let kg = (samples?.first as? HKQuantitySample)?
                .quantity.doubleValue(for: .gramUnit(with: .kilo)) ?? 0
            DispatchQueue.main.async {
                self.weightKg = kg
            }
        }
        healthStore.execute(query)
    }

    // MARK: - NEW: Latest BMI
    func fetchLatestBMI() {
        guard let bmiType = bmiType else { return }
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: bmiType,
                                  predicate: nil,
                                  limit: 1,
                                  sortDescriptors: [sortDescriptor]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
                return
            }
            // BMI birimsiz (count)
            let value = (samples?.first as? HKQuantitySample)?
                .quantity.doubleValue(for: HKUnit.count()) ?? 0
            DispatchQueue.main.async {
                self.bmi = value
            }
        }
        healthStore.execute(query)
    }

    // MARK: - NEW: Latest Blood Pressure (Systolic / Diastolic)
    func fetchLatestBloodPressure() {
        guard let systolicType = bpSystolicType,
              let diastolicType = bpDiastolicType else { return }

        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)

        // Sistolik
        let qSys = HKSampleQuery(sampleType: systolicType,
                                 predicate: nil,
                                 limit: 1,
                                 sortDescriptors: [sort]) { [weak self] _, samples, error in
            guard let self = self else { return }
            if let error = error {
                DispatchQueue.main.async { self.lastError = error }
            }
            let sys = (samples?.first as? HKQuantitySample)?
                .quantity.doubleValue(for: .millimeterOfMercury()) ?? 0

            // Diyastolik
            let qDia = HKSampleQuery(sampleType: diastolicType,
                                     predicate: nil,
                                     limit: 1,
                                     sortDescriptors: [sort]) { [weak self] _, samples, error in
                guard let self = self else { return }
                if let error = error {
                    DispatchQueue.main.async { self.lastError = error }
                }
                let dia = (samples?.first as? HKQuantitySample)?
                    .quantity.doubleValue(for: .millimeterOfMercury()) ?? 0

                DispatchQueue.main.async {
                    self.bloodPressureSystolic = sys
                    self.bloodPressureDiastolic = dia
                }
            }
            self.healthStore.execute(qDia)
        }
        healthStore.execute(qSys)
    }
}

