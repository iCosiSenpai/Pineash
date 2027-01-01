//
//  AddDownloadView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/13.
//

import ApplePackage
import ButtonKit
import SwiftUI

/// Downloads an app the store search no longer shows.
struct AddDownloadView: View {
    @State private var bundleID = ""
    @State private var entityType = EntityType.iPhone
    @State private var selection: AppStore.UserAccount.ID?
    @State private var errorMessage: String?
    @State private var addingAccount = false
    @State private var store = AppStore.this
    @FocusState private var isFieldFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private var account: AppStore.UserAccount? {
        store.accounts.first { $0.id == selection } ?? store.accounts.first
    }

    var body: some View {
        Form {
            Section {
                TextField("Bundle ID", text: $bundleID, prompt: Text(verbatim: "com.example.app"))
                    .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                #endif
                    .focused($isFieldFocused)
                Picker("Device", selection: $entityType) {
                    ForEach(EntityType.allCases, id: \.self) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
            } footer: {
                Text("Useful for apps that no longer appear in search.")
            }

            Section {
                if store.accounts.isEmpty {
                    Button("Add an Apple Account") { addingAccount = true }
                } else {
                    Picker("Account", selection: Binding { account?.id } set: { selection = $0 }) {
                        ForEach(store.accounts) { account in
                            Text(store.demoMode ? "••••••" : account.account.email)
                                .tag(Optional(account.id))
                        }
                    }
                }
            }

            Section {
                AsyncButton {
                    isFieldFocused = false
                    do {
                        try await download()
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                        throw error
                    }
                } label: {
                    Text("Download")
                }
                .disabledWhenLoading()
                .disabled(bundleID.isEmpty || account == nil)
            } footer: {
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Download by Bundle ID")
        .onAppear { isFieldFocused = true }
        .sheet(isPresented: $addingAccount) { AddAccountSheet() }
    }

    private func download() async throws {
        guard let account else { return }
        let region = ApplePackage.Configuration.countryCode(for: account.account.store) ?? "US"
        let software = try await ApplePackage.Lookup.lookup(
            bundleID: bundleID.trimmingCharacters(in: .whitespacesAndNewlines),
            countryCode: region,
            entityType: entityType,
        )
        _ = try await Downloads.this.obtain(.init(software: software, entityType: entityType), accountID: account.id)
    }
}
