//
//  DebugSeeder.swift
//  Afina
//
//  Fills the local cache with demo accounts and operations so the UI can be
//  checked without a running API service and Keycloak.
//
//  Enabled only with the `-afina-demo-data` launch argument.
//

import Caching
import AfinaNet
import Foundation

enum DebugSeeder {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-afina-demo-data")
    }

    /// `-afina-selftest` exercises the cache and the store layer without UI input,
    /// so the write path can be verified in the Simulator.
    static var isSelfTest: Bool {
        ProcessInfo.processInfo.arguments.contains("-afina-selftest")
    }

    /// `-afina-syncprobe` signs in with the credentials from `AFINA_PROBE_LOGIN`
    /// and `AFINA_PROBE_PASSWORD`, then runs one real sync against the API.
    /// Used to prove the wire format end to end; prints to the console.
    static var isSyncProbe: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-afina-syncprobe")
        #else
        false
        #endif
    }

    static func runSyncProbe(auth: AuthService, sync: SyncService, cache: FinanceCache) async {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        guard let login = env["AFINA_PROBE_LOGIN"], let password = env["AFINA_PROBE_PASSWORD"] else {
            print("[probe] FAIL missing AFINA_PROBE_LOGIN / AFINA_PROBE_PASSWORD")
            return
        }

        print("[probe] signing in as \(login)")
        do {
            _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LoggedInUser, Error>) in
                auth.login(login: login, password: password) { result in
                    continuation.resume(with: result)
                }
            }
        } catch {
            print("[probe] FAIL login: \(error)")
            return
        }
        print("[probe] signed in")

        do {
            let result = try await sync.sync()
            print("[probe] sync OK: \(result.summary)")
        } catch {
            print("[probe] FAIL sync: \(error)")
            return
        }

        let accounts = await cache.loadAccounts()
        let transactions = await cache.loadTransactions()
        print("[probe] cached accounts=\(accounts.count) transactions=\(transactions.count)")
        print("[probe] kinds: " + Set(accounts.map(\.kind.title)).sorted().joined(separator: ","))
        if let first = transactions.first {
            print("[probe] sample: \(first.kind.apiValue) \(first.amount) \(first.date)")
        }
        if transactions.count > 1 {
            let kinds = Set(transactions.map(\.kind.apiValue)).sorted()
            print("[probe] transaction kinds: " + kinds.joined(separator: ","))
        }

        // push a local edit back: the write path needs a positive amount and an
        // ISO-8601 timestamp, both of which the API service is strict about
        guard let account = accounts.first else {
            print("[probe] FAIL no account to write to")
            return
        }
        let local = FinanceTransaction(
            id: UUID().uuidString,
            accountId: account.id,
            categoryId: nil,
            actorUserId: nil,
            amount: -12.5,
            date: Date(),
            details: "probe \(UUID().uuidString.prefix(8))",
            kind: .expense,
            targetAccountId: nil,
            isDirty: true
        )
        await cache.save(local)
        print("[probe] queued a local expense \(local.amount)")

        do {
            let pushed = try await sync.sync()
            print("[probe] push OK: \(pushed.summary)")
        } catch {
            print("[probe] FAIL push: \(error)")
            return
        }

        // now delete a record the server already has, the way the editor does
        do {
            let deleted = try await sync.sync()
            print("[probe] second sync: \(deleted.summary)")
        } catch {
            print("[probe] FAIL second sync: \(error)")
            return
        }

        if let stored = await cache.loadTransactions().first(where: { $0.id == local.id }) {
            print("[probe] after push: id=\(stored.id) dirty=\(stored.isDirty) serverKnown=\(stored.isServerKnown)")
            await cache.delete(id: stored.id)
            let pending = await cache.pendingChanges()
            print("[probe] queued deletions=\(pending.deleted.count) ids=\(pending.deleted.map(\.id))")
            do {
                let result = try await sync.sync()
                print("[probe] delete sync OK: \(result.summary)")
            } catch {
                print("[probe] FAIL delete sync: \(error)")
            }
        }

        let afterPush = await cache.loadTransactions()
        if let stored = afterPush.first(where: { $0.id == local.id }) {
            print("[probe] write round trip OK: amount=\(stored.amount) date=\(stored.date) dirty=\(stored.isDirty)")
        } else {
            print("[probe] write round trip: record not found locally after push")
        }
        #endif
    }

    /// `-afina-importprobe` reads the Sber statement bundled for the Simulator,
    /// files it the way the review screen does and reports what landed in the
    static func runSelfTest(cache: FinanceCache) async {
        let accounts = await cache.loadAccounts()
        guard let account = accounts.first else {
            print("[selftest] FAIL no accounts")
            return
        }

        // create
        let created = FinanceTransaction(
            id: UUID().uuidString,
            accountId: account.id,
            amount: -42.5,
            date: Date(),
            details: "Self test expense",
            kind: .expense
        )
        await cache.save(created)

        // edit
        var edited = created
        edited.details = "Self test expense (edited)"
        edited.amount = -84.25
        await cache.save(edited)

        let pendingAfterSave = await cache.pendingChanges()
        print("[selftest] pending after save: created=\(pendingAfterSave.createdOrUpdated.count) deleted=\(pendingAfterSave.deleted.count)")
        print("[selftest] loaded edited record: " + String(describing: await cache
            .loadTransactions()
            .first { $0.id == created.id }?.details))

        // delete (the record is dirty, so it never reached the server and is removed at once)
        await cache.delete(id: created.id)
        let pendingAfterDelete = await cache.pendingChanges()
        let stillVisible = await cache.loadTransactions().contains { $0.id == created.id }
        print("[selftest] after delete: pending=\(pendingAfterDelete.count) stillVisible=\(stillVisible)")

        // delete a synced record: it must stay hidden and be queued for the cloud
        guard let synced = await cache.loadTransactions().first(where: { !$0.isDirty }) else {
            print("[selftest] no synced record to delete")
            return
        }
        await cache.delete(id: synced.id)
        let pendingAfterSyncedDelete = await cache.pendingChanges()
        let visibleAfter = await cache.loadTransactions().contains { $0.id == synced.id }
        print("[selftest] synced delete: queued=\(pendingAfterSyncedDelete.deleted.count) visible=\(visibleAfter)")

        // account editor: save a new account with a currency and read it back
        let newAccount = FinanceAccount(
            id: "acc-probe",
            familyId: account.familyId,
            name: "Probe USD",
            kind: .savings,
            currency: "USD",
            initialBalance: 250
        )
        await cache.save(account: newAccount)
        let savedAccounts = await cache.loadAccounts()
        if let stored = savedAccounts.first(where: { $0.id == "acc-probe" }) {
            print("[selftest] account saved: name=\(stored.name) currency=\(stored.currency) kind=\(stored.kind.rawValue) balance=\(stored.initialBalance)")

            // changing the currency keeps the same record
            var edited = stored
            edited.currency = "GBP"
            await cache.save(account: edited)
            let afterEdit = await cache.loadAccounts().first { $0.id == "acc-probe" }
            print("[selftest] currency changed=\(afterEdit?.currency == "GBP") count=\(await cache.loadAccounts().count)")
        } else {
            print("[selftest] FAIL account not saved")
        }

        let stats = await cache.statistics()
        print("[selftest] stats total=\(stats.totalTransactions) pending=\(stats.pending)")

        // attribution: a transaction keeps the family member it was assigned to
        let members = await cache.loadUsers()
        print("[selftest] members=\(members.count) names=\(members.map(\.displayName).joined(separator: ","))")
        if let member = members.first {
            var attributed = FinanceTransaction(
                id: UUID().uuidString,
                accountId: account.id,
                amount: -5,
                date: Date(),
                details: "attributed",
                kind: .expense
            )
            attributed.actorUserId = member.id
            await cache.save(attributed)

            let reloaded = await cache.loadTransactions()
            if let stored = reloaded.first(where: { $0.id == attributed.id }) {
                print("[selftest] attribution stored=\(stored.actorUserId == member.id)")

                // detaching drops the reference
                attributed.actorUserId = nil
                attributed.isDirty = true
                await cache.save(attributed)
                let detached = await cache.loadTransactions()
                print("[selftest] detachment cleared=\(detached.first { $0.id == attributed.id }?.actorUserId == nil)")
            } else {
                print("[selftest] FAIL attributed record not found")
            }
        }
    }

    static func seedIfNeeded(cache: FinanceCache) async {
        guard isEnabled || isSelfTest else { return }
        let existing = await cache.loadTransactions()
        guard existing.isEmpty else { return }

        let accounts = [
            FinanceAccount(id: "acc-main", familyId: "fam-1", name: "Main account",
                           kind: .checking, currency: "EUR", initialBalance: 1250),
            FinanceAccount(id: "acc-cash", familyId: "fam-1", name: "Cash",
                           kind: .cash, currency: "EUR", initialBalance: 120),
            FinanceAccount(id: "acc-savings", familyId: "fam-1", name: "Savings",
                           kind: .savings, currency: "EUR", initialBalance: 4800)
        ]
        await cache.replaceAccounts(accounts)

        // family members, so the "Who paid" picker has content without a sync
        let members = [
            FinanceUser(id: "user-michael", familyId: "fam-1", email: "michael@example.com", displayName: "Michael"),
            FinanceUser(id: "user-anna", familyId: "fam-1", email: "anna@example.com", displayName: "Anna"),
            FinanceUser(id: "user-kid", familyId: "fam-1", email: "kid@example.com", displayName: "Max")
        ]
        await cache.replaceUsers(members)

        // categories, so the reports group the operations without a sync
        let categories = [
            FinanceCategory(id: "cat-salary", name: "Salary", hexColor: "#2e7d32", kind: .income),
            FinanceCategory(id: "cat-freelance", name: "Freelance", hexColor: "#00897b", kind: .income),
            FinanceCategory(id: "cat-groceries", name: "Groceries", hexColor: "#c62828", kind: .expense),
            FinanceCategory(id: "cat-cafe", name: "Café", hexColor: "#6d4c41", kind: .expense),
            FinanceCategory(id: "cat-home", name: "Home", hexColor: "#5e35b1", kind: .expense),
            FinanceCategory(id: "cat-transport", name: "Transport", hexColor: "#1565c0", kind: .expense),
            FinanceCategory(id: "cat-health", name: "Health", hexColor: "#ad1457", kind: .expense)
        ]
        await cache.replaceCategories(categories)

        let calendar = Calendar.current
        let now = Date()
        var transactions = [FinanceTransaction]()

        let samples: [(Int, Double, TransactionKind, String, String, String, String?)] = [
            (0, 2400, .income, "Salary", "acc-main", "cat-salary", "user-michael"),
            (1, 62.4, .expense, "Groceries", "acc-main", "cat-groceries", "user-anna"),
            (2, 12.9, .expense, "Coffee", "acc-cash", "cat-cafe", "user-michael"),
            (4, 130, .expense, "Utilities", "acc-main", "cat-home", "user-anna"),
            (6, 300, .income, "Freelance", "acc-main", "cat-freelance", "user-michael"),
            (9, 45.5, .expense, "Fuel", "acc-cash", "cat-transport", "user-kid"),
            (12, 89, .expense, "Pharmacy", "acc-main", "cat-health", "user-anna"),
            (18, 15, .expense, "Parking", "acc-cash", "cat-transport", "user-michael"),
            (25, 700, .income, "Bonus", "acc-main", "cat-salary", "user-michael"),
            (35, 210, .expense, "Clothes", "acc-main", "cat-groceries", "user-anna"),
            (50, 55, .expense, "Books", "acc-cash", "cat-cafe", "user-kid"),
            (70, 1200, .expense, "Rent", "acc-main", "cat-home", "user-michael")
        ]

        for (dayOffset, amount, kind, details, accountId, categoryId, actorUserId) in samples {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            transactions.append(
                FinanceTransaction(
                    id: UUID().uuidString,
                    accountId: accountId,
                    categoryId: categoryId,
                    actorUserId: actorUserId,
                    amount: kind.signedAmount(amount),
                    date: date,
                    details: details,
                    kind: kind,
                    isDirty: false
                )
            )
        }

        for transaction in transactions {
            await cache.save(transaction)
            await cache.markSynced(id: transaction.id)
        }
    }
}
