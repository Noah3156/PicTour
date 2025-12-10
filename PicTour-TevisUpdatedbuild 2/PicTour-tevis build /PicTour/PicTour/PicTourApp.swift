//
//  PicTourApp.swift
//  PicTour
//
//  Created by Noah N Segura on 12/3/25.
//

import SwiftUI
import FirebaseCore

@main
struct PicTourApp: App {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var postsStore = UserPostsStore.shared
    
    init() {
        // Configure Firebase
        FirebaseApp.configure()
    }
    
    var body: some Scene {
        WindowGroup {
            if authViewModel.isAuthenticated {
                MainTabView(onSignIn: {
                    authViewModel.signOut()
                })
                .environmentObject(authViewModel)
                .environmentObject(postsStore)
            } else {
                ContentView()
                    .environmentObject(authViewModel)
            }
        }
    }
}
