//
//  AccountView.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import SwiftUI

struct AccountView: View {
    #if os(macOS)
        var body: some View {
            NavigationStack {
                AccountList()
            }
        }
    #else
        /// Pushed from Settings, which already owns the navigation stack.
        var body: some View {
            AccountList()
        }
    #endif
}

private struct AccountList: View {
    @State private var store = AppStore.this
    @State private var addingAccount = false

    var body: some View {
        content
            .navigationTitle("Accounts")
            .navigationDestination(for: AppStore.UserAccount.ID.self) { AccountDetailView(accountId: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addingAccount = true
                    } label: {
                        Label("Add Account", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $addingAccount) { AddAccountSheet() }
    }

    @ViewBuilder
    private var content: some View {
        if store.accounts.isEmpty {
            ContentUnavailableView {
                Label("No Accounts", systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text("Add an Apple Account for each region you want to download apps from.")
            } actions: {
                Button("Add Account") { addingAccount = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            Form {
                Section {
                    ForEach(store.accounts) { account in
                        NavigationLink(value: account.id) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.demoMode ? "••••••" : account.account.email)
                                Text(StoreRegion.name(forStore: account.account.store))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } footer: {
                    #if os(macOS)
                        Text("Accounts are kept in this Mac's keychain.")
                    #else
                        Text("Accounts are kept in your Keychain and sync between your iPhone and iPad through iCloud Keychain.")
                    #endif
                }
            }
            .formStyle(.grouped)
        }
    }
}
