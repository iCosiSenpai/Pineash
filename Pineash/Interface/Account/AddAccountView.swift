//
//  AddAccountView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import ButtonKit
import SwiftUI

/// The sign-in form with the frame each platform expects around it.
struct AddAccountSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AddAccountView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 380, idealHeight: 420)
        #endif
    }
}

struct AddAccountView: View {
    @State private var vm = AppStore.this
    @Environment(\.dismiss) private var dismiss

    @State private var email: String = ""
    @State private var password: String = ""
    @State private var isPasswordHidden = true

    @State private var codeRequired: Bool = false
    @State private var code: String = ""

    @State private var authenticator: ApplePackage.Authenticator?
    @State private var isAuthenticating = false
    @State private var error: Error?

    var body: some View {
        Form {
            Section {
                TextField("Email", text: $email)
                #if os(iOS)
                    .disableAutocorrection(true)
                    .autocapitalization(.none)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                #endif
                if isPasswordHidden {
                    SecureField("Password", text: $password)
                    #if os(iOS)
                        .textContentType(.password)
                    #endif
                } else {
                    TextField(text: $password) {
                        Text("Password")
                            .font(.body)
                    }
                    #if os(iOS)
                    .disableAutocorrection(true)
                    .autocapitalization(.none)
                    .textContentType(.password)
                    #endif
                    .font(.body.monospaced())
                }
            } header: {
                HStack {
                    Text("Apple Account")
                    Spacer()
                    Button(isPasswordHidden ? "Show Password" : "Hide Password") {
                        isPasswordHidden.toggle()
                    }
                    .disabled(password.isEmpty)
                }
            } footer: {
                Text("Used only to talk to Apple's servers, and kept in your Keychain. A secondary account is safer than your main one: Apple does not support apps like this.")
            }
            if codeRequired {
                Section {
                    TextField("Verification Code", text: $code)
                    #if os(iOS)
                        .disableAutocorrection(true)
                        .autocapitalization(.none)
                        .keyboardType(.numberPad)
                    #endif
                } header: {
                    Text("Verification Code")
                } footer: {
                    Text("Enter the code Apple sent to your devices. If none arrived, sign in at account.apple.com to get one. If you do not use two-factor authentication, check your password instead.")
                }
                .transition(.opacity)
            }
            Section {
                AsyncButton {
                    isAuthenticating = true
                    defer { isAuthenticating = false }
                    logger.info("starting authentication for user")
                    do {
                        let session: ApplePackage.Authenticator
                        if let authenticator {
                            session = authenticator
                        } else {
                            session = try await ApplePackage.Authenticator()
                            authenticator = session
                        }
                        _ = try await vm.authenticate(email: email, password: password, code: code, using: session)
                        logger.info("authentication successful for user")
                        dismiss()
                    } catch {
                        logger.error("authentication failed: \(error.localizedDescription)")
                        self.error = error
                        if case ApplePackage.AuthenticationError.verificationCodeRequired = error {
                            codeRequired = true
                        }
                        throw error
                    }
                } label: {
                    Text("Sign In")
                }
                .disabledWhenLoading()
                .disabled(email.isEmpty || password.isEmpty)
            } footer: {
                if let error {
                    Text(message(for: error))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                        .transition(.opacity)
                }
            }
        }
        .disabled(isAuthenticating)
        .formStyle(.grouped)
        .animation(.spring, value: codeRequired)
        .onChange(of: email) { resetAuthentication() }
        .onChange(of: password) { resetAuthentication() }
        #if os(iOS)
            .listStyle(.insetGrouped)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .navigationTitle("Add Account")
    }

    private func message(for error: Error) -> String {
        if case ApplePackage.AuthenticationError.verificationCodeRequired = error {
            return String(localized: "Apple asked for a verification code.")
        }
        return error.localizedDescription
    }

    private func resetAuthentication() {
        authenticator = nil
        codeRequired = false
        code = ""
        error = nil
    }
}
