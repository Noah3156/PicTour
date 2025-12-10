//
//  AuthViewModel.swift
//  PicTour
//
//  Unified authentication view model using Firebase Auth
//

import SwiftUI
import FirebaseAuth
import Combine
import FirebaseFirestore

@MainActor
class AuthViewModel: ObservableObject {
    @Published var currentUser: User?
    @Published var isGuestMode: Bool = false
    @Published var errorMessage: String?
    @Published var isLoading: Bool = false
    
    private var authStateListener: AuthStateDidChangeListenerHandle?
    
    init() {
        // Listen to Firebase Auth state changes
        authStateListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.currentUser = user
                // If user signs out and wasn't in guest mode, clear guest mode
                if user == nil && self?.isGuestMode == false {
                    self?.isGuestMode = false
                }
            }
        }
    }
    
    deinit {
        if let listener = authStateListener {
            Auth.auth().removeStateDidChangeListener(listener)
        }
    }
    
    var isAuthenticated: Bool {
        currentUser != nil || isGuestMode
    }
    
    // MARK: - Sign Up
    
    func createAccount(email: String, password: String, name: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)
            
            // Update user profile with display name
            let changeRequest = result.user.createProfileChangeRequest()
            changeRequest.displayName = name
            try await changeRequest.commitChanges()
            
            // Create user document in Firestore
            await createUserDocument(userId: result.user.uid, email: email, name: name)
            
            currentUser = result.user
            isGuestMode = false
            
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    // MARK: - Sign In
    
    func signIn(email: String, password: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            let result = try await Auth.auth().signIn(withEmail: email, password: password)
            currentUser = result.user
            isGuestMode = false
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    // MARK: - Guest Mode
    
    func continueAsGuest() {
        isGuestMode = true
        currentUser = nil
        errorMessage = nil
    }
    
    // MARK: - Sign Out
    
    func signOut() {
        do {
            try Auth.auth().signOut()
            currentUser = nil
            isGuestMode = false
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    // MARK: - Helper Methods
    
    private func createUserDocument(userId: String, email: String, name: String) async {
        do {
            try await FirestoreService.shared.createOrUpdateUser(
                userId: userId,
                email: email,
                name: name
            )
        } catch {
            print("Error creating user document: \(error.localizedDescription)")
            // Don't fail the sign-up process if user document creation fails
        }
    }
}

