package com.bearmoni.afina.data.repository

import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser

/**
 * What the sync engine needs from the network layer,
 * mirrors `FinanceRemoteService` from `Caching/SyncService.swift`.
 */
interface FinanceRemoteService {
    suspend fun fetchAccounts(): List<FinanceAccount>

    suspend fun fetchUsers(): List<FinanceUser>

    suspend fun fetchCategories(): List<FinanceCategory>

    suspend fun fetchTransactions(): List<FinanceTransaction>

    suspend fun create(transaction: FinanceTransaction): FinanceTransaction

    suspend fun update(transaction: FinanceTransaction): FinanceTransaction

    suspend fun deleteTransaction(transaction: FinanceTransaction)

    /** creates a family member without a sign-in account (used by the editor) */
    suspend fun createMember(displayName: String): FinanceUser

    /** account management; the Android editor creates accounts directly, not via sync */
    suspend fun createAccount(account: FinanceAccount): FinanceAccount

    suspend fun updateAccount(account: FinanceAccount): FinanceAccount

    suspend fun deleteAccount(accountId: String)

    /**
     * Deletes every record of the signed in user on the API service.
     * Port of `FinanceApiService.deleteAllData` (iOS); irreversible.
     */
    suspend fun deleteAllData()
}