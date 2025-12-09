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
    @State private var showSignUp = false
    
    enum Field: Hashable {
        case email, password
    }
    
    var body: some View {
        if showMapView {
            MainTabView(onSignIn: {
                withAnimation {
                    showMapView = false
                }
            })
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
                                    showSignUp = true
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
            .sheet(isPresented: $showSignUp) {
                SignUpView(onSignUpSuccess: { email in
                    showSignUp = false
                    viewModel.email = email
                    showMapView = true
                })
            }
            }
        }
    }
}

// MARK: - Sign Up View
struct SignUpView: View {
    @StateObject private var viewModel = SignUpViewModel()
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: SignUpField?
    
    let onSignUpSuccess: (String) -> Void
    
    enum SignUpField: Hashable {
        case name, email, password, confirmPassword
    }
    
    var body: some View {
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
                    VStack(spacing: 32) {
                        // Header
                        VStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.blue.opacity(0.2), Color.purple.opacity(0.2)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 80, height: 80)
                                
                                Image(systemName: "person.badge.plus")
                                    .font(.system(size: 36))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.blue, .purple],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                            }
                            
                            Text("Create Account")
                                .font(.system(size: 28, weight: .bold))
                            
                            Text("Join PicTour and start exploring")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 20)
                        
                        // Form
                        VStack(spacing: 20) {
                            // Name Field
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Full Name")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.secondary)
                                
                                HStack {
                                    Image(systemName: "person.fill")
                                        .foregroundColor(.secondary)
                                    
                                    TextField("Your name", text: $viewModel.name)
                                        #if os(iOS)
                                        .textContentType(.name)
                                        .autocapitalization(.words)
                                        .submitLabel(.next)
                                        #endif
                                        .focused($focusedField, equals: .name)
                                        .onSubmit { focusedField = .email }
                                }
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(focusedField == .name ? Color.blue : Color.separator, lineWidth: focusedField == .name ? 2 : 1)
                                )
                                .shadow(color: .black.opacity(0.05), radius: 5)
                            }
                            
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
                                
                                if !viewModel.email.isEmpty && !viewModel.isEmailValid {
                                    Text("Please enter a valid email")
                                        .font(.caption)
                                        .foregroundColor(.red)
                                }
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
                                        TextField("Create a password", text: $viewModel.password)
                                            .focused($focusedField, equals: .password)
                                            #if os(iOS)
                                            .submitLabel(.next)
                                            #endif
                                            .onSubmit { focusedField = .confirmPassword }
                                    } else {
                                        SecureField("Create a password", text: $viewModel.password)
                                            .focused($focusedField, equals: .password)
                                            #if os(iOS)
                                            .submitLabel(.next)
                                            #endif
                                            .onSubmit { focusedField = .confirmPassword }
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
                                
                                // Password strength indicator
                                if !viewModel.password.isEmpty {
                                    HStack(spacing: 4) {
                                        ForEach(0..<4) { index in
                                            RoundedRectangle(cornerRadius: 2)
                                                .fill(index < viewModel.passwordStrength ? viewModel.passwordStrengthColor : Color.gray.opacity(0.3))
                                                .frame(height: 4)
                                        }
                                    }
                                    
                                    Text(viewModel.passwordStrengthText)
                                        .font(.caption)
                                        .foregroundColor(viewModel.passwordStrengthColor)
                                }
                            }
                            
                            // Confirm Password Field
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Confirm Password")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.secondary)
                                
                                HStack {
                                    Image(systemName: "lock.fill")
                                        .foregroundColor(.secondary)
                                    
                                    if viewModel.isConfirmPasswordVisible {
                                        TextField("Confirm your password", text: $viewModel.confirmPassword)
                                            .focused($focusedField, equals: .confirmPassword)
                                            #if os(iOS)
                                            .textContentType(.newPassword)
                                            .autocapitalization(.none)
                                            .autocorrectionDisabled()
                                            .submitLabel(.done)
                                            #endif
                                            .onSubmit {
                                                focusedField = nil
                                                if viewModel.canSubmit {
                                                    Task { await viewModel.signUp() }
                                                }
                                            }
                                    } else {
                                        SecureField("Confirm your password", text: $viewModel.confirmPassword)
                                            .focused($focusedField, equals: .confirmPassword)
                                            #if os(iOS)
                                            .textContentType(.newPassword)
                                            .submitLabel(.done)
                                            #endif
                                            .onSubmit {
                                                focusedField = nil
                                                if viewModel.canSubmit {
                                                    Task { await viewModel.signUp() }
                                                }
                                            }
                                    }
                                    
                                    Button {
                                        viewModel.isConfirmPasswordVisible.toggle()
                                    } label: {
                                        Image(systemName: viewModel.isConfirmPasswordVisible ? "eye.slash.fill" : "eye.fill")
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding()
                                .background(Color.systemBackground)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(focusedField == .confirmPassword ? Color.blue : Color.separator, lineWidth: focusedField == .confirmPassword ? 2 : 1)
                                )
                                .shadow(color: .black.opacity(0.05), radius: 5)
                                
                                // Show match status only after user has typed something
                                if viewModel.confirmPassword.count >= 3 {
                                    HStack(spacing: 6) {
                                        Image(systemName: viewModel.passwordsMatch ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundColor(viewModel.passwordsMatch ? .green : .red)
                                        Text(viewModel.passwordsMatch ? "Passwords match" : "Passwords don't match")
                                            .font(.caption)
                                            .foregroundColor(viewModel.passwordsMatch ? .green : .red)
                                    }
                                }
                            }
                            
                            // Sign Up Button
                            Button {
                                focusedField = nil
                                Task {
                                    await viewModel.signUp()
                                    if viewModel.signUpSuccessful {
                                        onSignUpSuccess(viewModel.email)
                                    }
                                }
                            } label: {
                                HStack {
                                    if viewModel.isLoading {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text("Create Account")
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
                            .disabled(viewModel.isLoading || !viewModel.canSubmit)
                            .padding(.top, 8)
                            
                            // Already have account
                            HStack(spacing: 4) {
                                Text("Already have an account?")
                                    .foregroundColor(.secondary)
                                Button("Log In") {
                                    dismiss()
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 32, height: 32)
                            .background(Color(.systemGray6))
                            .clipShape(Circle())
                    }
                }
            }
            .alert("Sign Up Error", isPresented: $viewModel.showError) {
                Button("OK") { viewModel.showError = false }
            } message: {
                Text(viewModel.errorMessage)
            }
        }
    }
}

// MARK: - Sign Up ViewModel
@MainActor
class SignUpViewModel: ObservableObject {
    @Published var name = ""
    @Published var email = ""
    @Published var password = ""
    @Published var confirmPassword = ""
    @Published var isPasswordVisible = false
    @Published var isConfirmPasswordVisible = false
    @Published var isLoading = false
    @Published var showError = false
    @Published var errorMessage = ""
    @Published var signUpSuccessful = false
    
    var isEmailValid: Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        return NSPredicate(format:"SELF MATCHES %@", emailRegex).evaluate(with: email)
    }
    
    var isPasswordValid: Bool {
        password.count >= 6
    }
    
    var passwordsMatch: Bool {
        !confirmPassword.isEmpty && password == confirmPassword
    }
    
    var passwordStrength: Int {
        var strength = 0
        if password.count >= 6 { strength += 1 }
        if password.count >= 8 { strength += 1 }
        if password.range(of: "[A-Z]", options: .regularExpression) != nil { strength += 1 }
        if password.range(of: "[0-9!@#$%^&*]", options: .regularExpression) != nil { strength += 1 }
        return strength
    }
    
    var passwordStrengthText: String {
        switch passwordStrength {
        case 0: return "Too weak"
        case 1: return "Weak"
        case 2: return "Fair"
        case 3: return "Good"
        case 4: return "Strong"
        default: return ""
        }
    }
    
    var passwordStrengthColor: Color {
        switch passwordStrength {
        case 0, 1: return .red
        case 2: return .orange
        case 3: return .yellow
        case 4: return .green
        default: return .gray
        }
    }
    
    var canSubmit: Bool {
        !name.isEmpty && isEmailValid && isPasswordValid && passwordsMatch && !isLoading
    }
    
    func signUp() async {
        guard canSubmit else {
            if name.isEmpty {
                errorMessage = "Please enter your name"
            } else if !isEmailValid {
                errorMessage = "Please enter a valid email address"
            } else if !isPasswordValid {
                errorMessage = "Password must be at least 6 characters"
            } else if !passwordsMatch {
                errorMessage = "Passwords don't match"
            }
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
        
        // Check if email already exists
        let existingAccounts = UserDefaults.standard.dictionary(forKey: "PicTourAccounts") as? [String: [String: String]] ?? [:]
        
        if existingAccounts[email.lowercased()] != nil {
            errorMessage = "An account with this email already exists"
            showError = true
            isLoading = false
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
            #endif
            return
        }
        
        // Save new account
        var accounts = existingAccounts
        accounts[email.lowercased()] = [
            "name": name,
            "password": password
        ]
        UserDefaults.standard.set(accounts, forKey: "PicTourAccounts")
        
        // Save current user
        UserDefaults.standard.set(email.lowercased(), forKey: "PicTourCurrentUser")
        UserDefaults.standard.set(name, forKey: "PicTourCurrentUserName")
        
        print("✅ Account created successfully for \(email)")
        signUpSuccessful = true
        
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
        
        isLoading = false
    }
}

// MARK: - Login ViewModel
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
        
        // Check saved accounts
        let accounts = UserDefaults.standard.dictionary(forKey: "PicTourAccounts") as? [String: [String: String]] ?? [:]
        
        if let account = accounts[email.lowercased()],
           let savedPassword = account["password"],
           savedPassword == password {
            // Successful login with saved account
            UserDefaults.standard.set(email.lowercased(), forKey: "PicTourCurrentUser")
            if let name = account["name"] {
                UserDefaults.standard.set(name, forKey: "PicTourCurrentUserName")
            }
            print("✅ Login successful!")
            loginSuccessful = true
            
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            #endif
        } else if email.lowercased().contains("demo") && password == "demo123" {
            // Demo account for testing
            UserDefaults.standard.set(email.lowercased(), forKey: "PicTourCurrentUser")
            UserDefaults.standard.set("Demo User", forKey: "PicTourCurrentUserName")
            print("✅ Demo login successful!")
            loginSuccessful = true
            
            #if os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            #endif
        } else {
            errorMessage = "Invalid email or password. Create an account or use demo@pictour.com / demo123"
            showError = true
            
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
