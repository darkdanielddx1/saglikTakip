import Foundation
import FirebaseFirestore
import FirebaseFirestoreSwift

class FirestoreManager {
    private let db = Firestore.firestore()

    func saveHealthData(_ data: HealthData, for userID: String) {
        do {
            try db.collection("users")
                .document(userID)
                .setData(from: data) { error in
                    if let error = error {
                        print("Firestore kaydetme hatası: \(error.localizedDescription)")
                    } else {
                        print("Veri başarıyla kaydedildi!")
                    }
                }
        } catch {
            print("Firestore setData hatası: \(error.localizedDescription)")
        }
    }

    func fetchHealthData(for userID: String, completion: @escaping (HealthData?) -> Void) {
        db.collection("users")
            .document(userID)
            .getDocument { snapshot, error in
                if let error = error {
                    print("Firestore çekme hatası: \(error.localizedDescription)")
                    completion(nil)
                    return
                }

                if let snapshot = snapshot, snapshot.exists {
                    do {
                        let data = try snapshot.data(as: HealthData.self)
                        completion(data)
                    } catch {
                        print("Decode hatası: \(error.localizedDescription)")
                        completion(nil)
                    }
                } else {
                    completion(nil)
                }
            }
    }
}

