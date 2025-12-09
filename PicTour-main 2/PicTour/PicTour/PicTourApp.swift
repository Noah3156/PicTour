import SwiftUI
import FirebaseCore

// Firebase App Delegate - Add this to your MainTabView's App struct
class FirebaseAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        FirebaseApp.configure()
        return true
    }
}

// Helper view that wraps your app with Firebase auth
struct FirebaseAuthWrapper<Content: View>: View {
    @StateObject var authVM = AuthViewModel()
    @StateObject var spotService = SpotService()
    let content: () -> Content
    
    var body: some View {
        Group {
            if authVM.user == nil {
                AuthView()
                    .environmentObject(authVM)
            } else {
                content()
                    .environmentObject(authVM)
                    .environmentObject(spotService)
            }
        }
    }
}

