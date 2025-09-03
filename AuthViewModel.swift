import Foundation
import FirebaseAuth

class AuthViewModel: ObservableObject {
    @Published var user: User?

    init() {
        signInAnonymously()
    }

    func signInAnonymously() {
        Auth.auth().signInAnonymously { result, error in
            if let error = error {
                print("Auth hatası: \(error.localizedDescription)")
                return
            }
            self.user = result?.user
            print("Anonim kullanıcı ID: \(self.user?.uid ?? "")")
        }
    }
}

