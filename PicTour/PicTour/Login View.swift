//
//  ContentView.swift
//  PicTour Login
//
//  A complete, beautiful iOS login view in ONE file
//  Just copy this entire file into your Xcode project!
//

import SwiftUI
import Combine
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import UIKit
#endif

// MARK: - Platform-Specific Color Helpers
extension Color {
    static var systemBackground: Color {
        #if os(macOS)
        return Color(NSColor.controlBackgroundColor)
        #else
        return Color(UIColor.systemBackground)
        #endif
    }
    
    static var systemGray6: Color {
        #if os(macOS)
        return Color(NSColor.controlBackgroundColor).opacity(0.3)
        #else
        return Color(UIColor.systemGray6)
        #endif
    }
    
    static var separator: Color {
        #if os(macOS)
        return Color(NSColor.separatorColor)
        #else
        return Color(UIColor.separator)
        #endif
    }
}

// MARK: - Main Login View
struct ContentView: View {
    @StateObject private var viewModel = LoginViewModel()
    @FocusState private var focusedField: Field?
    @State private var showMapView = false
    
    enum Field: Hashable {
        case email, password
    }
    
    var body: some View {
        if showMapView {
            PhotoMapView()
        } else {
            NavigationStack {
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [Color.systemBackground, Color.systemGray6],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 40) {
                        // Logo & Title Section
                        VStack(spacing: 16) {
                            // Pictour logo image
                            Image("Pictour")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(height: 180)

                            
                            Text("Explore the world through pictures")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 40)
                        
                        // Form Section
                        VStack(spacing: 20) {
                            // Email Field
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Email")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.secondary)
                                
                                HStack {
                                    Image(systemName: "envelope.fill")
                                        .foregroundColor(.secondary)
                                    
                                    TextField("your@email.com", text: $viewModel.email)
                                        #if os(iOS)
                                        .textContentType(.emailAddress)
                                        .keyboardType(.emailAddress)
                                        .autocapitalization(.none)
                                        .autocorrectionDisabled()
                                        .submitLabel(.next)
                                        #endif
                                        .focused($focusedField, equals: .email)
                                        .onSubmit { focusedField = .password }
                                }
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(focusedField == .email ? Color.blue : Color.separator, lineWidth: focusedField == .email ? 2 : 1)
                                )
                                .shadow(color: .black.opacity(0.05), radius: 5)
                            }
                            
                            // Password Field
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Password")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.secondary)
                                
                                HStack {
                                    Image(systemName: "lock.fill")
                                        .foregroundColor(.secondary)
                                    
                                    if viewModel.isPasswordVisible {
                                        TextField("Enter your password", text: $viewModel.password)
                                            .focused($focusedField, equals: .password)
                                            #if os(iOS)
                                            .submitLabel(.go)
                                            #endif
                                            .onSubmit { Task { await viewModel.login() } }
                                    } else {
                                        SecureField("Enter your password", text: $viewModel.password)
                                            .focused($focusedField, equals: .password)
                                            #if os(iOS)
                                            .submitLabel(.go)
                                            #endif
                                            .onSubmit { Task { await viewModel.login() } }
                                    }
                                    
                                    Button {
                                        viewModel.isPasswordVisible.toggle()
                                    } label: {
                                        Image(systemName: viewModel.isPasswordVisible ? "eye.slash.fill" : "eye.fill")
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(focusedField == .password ? Color.blue : Color.separator, lineWidth: focusedField == .password ? 2 : 1)
                                )
                                .shadow(color: .black.opacity(0.05), radius: 5)
                            }
                            
                            // Forgot Password
                            HStack {
                                Spacer()
                                Button("Forgot Password?") {
                                    print("Forgot password tapped")
                                }
                                .font(.subheadline)
                                .fontWeight(.medium)
                            }
                            
                            // Login Button
                            Button {
                                focusedField = nil
                                Task { await viewModel.login() }
                            } label: {
                                HStack {
                                    if viewModel.isLoading {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text("Log In")
                                            .fontWeight(.semibold)
                                        Image(systemName: "arrow.right")
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    viewModel.canSubmit ?
                                    LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing) :
                                    LinearGradient(colors: [.gray.opacity(0.5)], startPoint: .leading, endPoint: .trailing)
                                )
                                .foregroundColor(.white)
                                .cornerRadius(12)
                                .shadow(color: viewModel.canSubmit ? .blue.opacity(0.3) : .clear, radius: 8, x: 0, y: 4)
                            }
                            .disabled(viewModel.isLoading)
                            .padding(.top, 8)
                            
                            // Divider
                            HStack {
                                Rectangle().fill(Color.separator).frame(height: 1)
                                Text("or").font(.subheadline).foregroundColor(.secondary)
                                Rectangle().fill(Color.separator).frame(height: 1)
                            }
                            .padding(.vertical)
                            
                            // Social Login Buttons
                            Button {
                                print("Apple login")
                            } label: {
                                HStack {
                                    Image(systemName: "apple.logo")
                                    Text("Continue with Apple")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.separator))
                            }
                            .foregroundColor(.primary)
                            
                            Button {
                                print("Google login")
                            } label: {
                                HStack {
                                    Image(systemName: "globe")
                                    Text("Continue with Google")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.separator))
                            }
                            .foregroundColor(.primary)
                            
                            // Continue as Guest Button
                            Button {
                                showMapView = true
                            } label: {
                                Text("Continue as Guest")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.systemBackground)
                                    .cornerRadius(12)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.separator))
                            }
                            .foregroundColor(.primary)
                            .padding(.top, 8)
                            
                            // Sign Up
                            HStack(spacing: 4) {
                                Text("Don't have an account?")
                                    .foregroundColor(.secondary)
                                Button("Sign Up") {
                                    print("Sign up tapped")
                                }
                                .fontWeight(.semibold)
                            }
                            .font(.subheadline)
                            .padding(.top)
                        }
                        .padding(.horizontal, 24)
                    }
                }
                #if os(iOS)
                .scrollDismissesKeyboard(.interactively)
                #endif
            }
            .alert("Login Error", isPresented: $viewModel.showError) {
                Button("OK") { viewModel.showError = false }
            } message: {
                Text(viewModel.errorMessage)
            }
            .onChange(of: viewModel.loginSuccessful) { _, newValue in
                if newValue {
                    showMapView = true
                }
            }
            }
        }
    }
}

// MARK: - ViewModel
@MainActor
class LoginViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var isPasswordVisible = false
    @Published var isLoading = false
    @Published var showError = false
    @Published var errorMessage = ""
    @Published var loginSuccessful = false
    
    var isEmailValid: Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        return NSPredicate(format:"SELF MATCHES %@", emailRegex).evaluate(with: email)
    }
    
    var isPasswordValid: Bool {
        password.count >= 6
    }
    
    var canSubmit: Bool {
        isEmailValid && isPasswordValid && !isLoading
    }
    
    func login() async {
        // Show validation errors if fields are invalid
        if !isEmailValid {
            errorMessage = "Please enter a valid email address"
            showError = true
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
            #endif
            return
        }
        
        if !isPasswordValid {
            errorMessage = "Password must be at least 6 characters"
            showError = true
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
            #endif
            return
        }
        
        isLoading = true
        
        // Simulate network call
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        
        // Test login: email must contain "test" and password >= 6 chars
        if email.lowercased().contains("test") && password.count >= 6 {
            print("✅ Login successful!")
            loginSuccessful = true
        } else {
            errorMessage = "Invalid email or password. Try test@example.com"
            showError = true
            
            // Haptic feedback (iOS only)
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
            #endif
        }
        
        isLoading = false
    }
}

// MARK: - Preview
#Preview {
    ContentView()
}
