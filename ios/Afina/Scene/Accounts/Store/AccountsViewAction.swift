//
//  AccountsViewAction.swift
//  Afina
//

import Caching
import Foundation

enum AccountsViewAction {
    case appeared
    case reload
    case accountTapped(FinanceAccount)
    case addAccountTapped
    case editAccountTapped(FinanceAccount)
    case showEmptyAccountsToggled(Bool)
}

enum AccountTransactionsAction {
    case appeared
    case reload
    case createTransactionTapped
    case transactionTapped(FinanceTransaction)
    case editAccountTapped
}
