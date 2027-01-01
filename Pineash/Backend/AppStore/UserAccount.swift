//
//  UserAccount.swift
//  Pineash
//
//  Created by 秋星桥 on 2024/7/11.
//

import ApplePackage
import Foundation

extension AppStore {
    struct UserAccount: Codable, Identifiable, Hashable, Equatable, Sendable {
        var id: String {
            account.email
        }

        var account: ApplePackage.Account

        init(account: ApplePackage.Account) {
            self.account = account
        }

        /// Enough to tell accounts apart, with nothing that can sign in.
        var withoutCredentials: UserAccount {
            var copy = self
            copy.account.password = ""
            copy.account.passwordToken = ""
            copy.account.cookie = []
            return copy
        }

        static func == (lhs: UserAccount, rhs: UserAccount) -> Bool {
            lhs.id == rhs.id
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(id)
        }
    }
}
