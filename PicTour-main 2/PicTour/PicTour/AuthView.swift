import SwiftUI

struct AuthView: View {
    @State private var email = ""
    @State private var password = ""
    @EnvironmentObject var authVM: AuthViewModel

    @State private var isLoginMode = true
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            Text(isLoginMode ? "Log In" : "Sign Up")
                .font(.title)
                .padding(.top, 40)

            TextField("Email", text: $email)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textFieldStyle(.roundedBorder)

            SecureField("Password", text: $password)
                .textContentType(isLoginMode ? .password : .newPassword)
                .textFieldStyle(.roundedBorder)

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.footnote)
            }

            Button(isLoginMode ? "Log In" : "Create Account") {
                Task {
                    // Clear any previous errors
                    errorMessage = nil
                    
                    // Basic email validation
                    if !email.contains("@") || !email.contains(".") {
                        errorMessage = "Please enter a valid email address"
                        return
                    }
                    
                    if password.count < 6 {
                        errorMessage = "Password must be at least 6 characters"
                        return
                    }
                    
                    do {
                        if isLoginMode {
                            try await authVM.signIn(email: email, password: password)
                        } else {
                            try await authVM.signUp(email: email, password: password)
                        }
                        errorMessage = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(email.isEmpty || password.isEmpty)

            Button(isLoginMode ? "Need an account? Sign up" : "Already have an account? Log in") {
                isLoginMode.toggle()
                errorMessage = nil
            }
            .font(.footnote)

            Spacer()
        }
        .padding()
    }
}

