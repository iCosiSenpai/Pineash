//
//  AccountDetailView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import ButtonKit
import SwiftUI

struct AccountDetailView: View {
    let accountId: AppStore.UserAccount.ID

    @State private var store = AppStore.this
    @State private var confirmingRemoval = false
    @State private var refreshResult: Result<Void, Error>?
    @Environment(\.dismiss) private var dismiss

    private var account: ApplePackage.Account? {
        store.accounts.first { $0.id == accountId }?.account
    }

    var body: some View {
        Form {
            if let account {
                Section {
                    CopyableRow(label: "Email", value: store.demoMode ? "••••••" : account.email)
                    LabeledContent("Region", value: StoreRegion.name(forStore: account.store))
                    CopyableRow(label: "Store ID", value: account.store, monospaced: true)
                    CopyableRow(
                        label: "Account ID",
                        value: store.demoMode ? "••••••" : account.directoryServicesIdentifier,
                        monospaced: true,
                    )
                }
                Section {
                    AsyncButton {
                        do {
                            try await store.rotate(id: accountId)
                            refreshResult = .success(())
                        } catch {
                            refreshResult = .failure(error)
                            throw error
                        }
                    } label: {
                        Text("Refresh Sign-In")
                    }
                    .disabledWhenLoading()
                } footer: {
                    switch refreshResult {
                    case nil:
                        Text("Signs in again with the saved password. Try this if downloads start failing.")
                    case .success:
                        Text("Signed in again.")
                    case let .failure(error):
                        Text(error.localizedDescription)
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Button("Remove Account", role: .destructive) { confirmingRemoval = true }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Account")
        .confirmationDialog("Remove this account?", isPresented: $confirmingRemoval) {
            Button("Remove", role: .destructive) {
                store.delete(id: accountId)
                dismiss()
            }
        } message: {
            #if os(macOS)
                Text("Downloaded apps stay.")
            #else
                Text("It is also removed from your other devices through iCloud Keychain. Downloaded apps stay.")
            #endif
        }
    }
}
