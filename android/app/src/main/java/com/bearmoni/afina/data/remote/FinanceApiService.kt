package com.bearmoni.afina.data.remote

import com.bearmoni.afina.data.auth.AuthService
import com.bearmoni.afina.data.model.FinanceAccount
import com.bearmoni.afina.data.model.FinanceCategory
import com.bearmoni.afina.data.model.FinanceTransaction
import com.bearmoni.afina.data.model.FinanceUser
import com.bearmoni.afina.data.repository.FinanceRemoteService
import com.bearmoni.afina.data.repository.FinanceRemoteWiper
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.DeserializationStrategy
import okhttp3.Request
import okhttp3.RequestBody

/**
 * The API service client for accounts, family members and transactions.
 *
 * Port of `AfinaNet/Finance/FinanceApiService.swift`: the bearer header is added
 * for every call, a 401 is retried once after a successful token refresh (what
 * `AuthedNetworkService` does), and a rejected session notifies `AuthService`
 * so the app asks for the password again.
 */
class FinanceApiService(
    private val config: ApiServiceConfiguration,
    private val auth: AuthService,
    private val transport: HttpTransport,
) : FinanceRemoteService,
    FinanceRemoteWiper {
    private val refreshMutex = Mutex()

    // accounts ---------------------------------------------------------------

    suspend fun getAccounts(): List<AccountDto> = get("api/accounts")

    suspend fun createAccountRecord(account: FinanceAccount): AccountDto = post("api/accounts", AccountPayload.from(account))

    suspend fun updateAccountRecord(account: FinanceAccount): AccountDto = put("api/accounts/${account.id}", AccountPayload.from(account))

    // users ------------------------------------------------------------------

    suspend fun getUsers(): List<UserDto> = get("api/users")

    /** The categories the operations are grouped by in the reports. */
    suspend fun getCategories(): List<CategoryDto> = get("api/categories")

    /** Adds a family member who does not sign in, so a transaction can still be attributed. */
    suspend fun createUser(
        displayName: String,
        email: String?,
    ): UserDto = post("api/users", CreateUserPayload(displayName = displayName, email = email))

    // transactions -----------------------------------------------------------

    suspend fun getTransactions(): List<TransactionDto> = get("api/transactions")

    suspend fun createTransaction(transaction: FinanceTransaction): TransactionDto =
        post("api/transactions", TransactionPayload.from(transaction, includeId = true))

    suspend fun updateTransaction(transaction: FinanceTransaction): TransactionDto =
        try {
            put("api/transactions/${transaction.id}", TransactionPayload.from(transaction, includeId = false))
        } catch (error: ApiFailure.Http) {
            if (error.status != 404) throw error
            // the record the caller wanted to update does not exist on the
            // server, so storing it is what the caller meant to achieve
            createTransaction(transaction)
        }

    suspend fun deleteTransaction(id: String) {
        try {
            delete("api/transactions/$id")
        } catch (error: ApiFailure.Http) {
            // the record is already gone on the server: the end state is the one
            // the caller asked for, so this is not a sync failure
            if (error.status != 404) throw error
        }
    }

    // remote service adapter (sync engine) -----------------------------------

    /** Deletes every record of the signed in user; the end state cannot be undone. */
    override suspend fun deleteAllData() {
        delete("api/data")
    }

    override suspend fun fetchAccounts(): List<FinanceAccount> = getAccounts().map { it.toModel() }

    override suspend fun fetchUsers(): List<FinanceUser> = getUsers().map { it.toModel() }

    override suspend fun fetchCategories(): List<FinanceCategory> = getCategories().map { it.toModel() }

    override suspend fun fetchTransactions(): List<FinanceTransaction> = getTransactions().map { it.toModel() }

    override suspend fun create(transaction: FinanceTransaction): FinanceTransaction = createTransaction(transaction).toModel()

    override suspend fun update(transaction: FinanceTransaction): FinanceTransaction = updateTransaction(transaction).toModel()

    override suspend fun createMember(displayName: String): FinanceUser =
        post<CreateUserPayload, UserDto>("api/users", CreateUserPayload(displayName = displayName)).toModel()

    override suspend fun createAccount(account: FinanceAccount): FinanceAccount = createAccountRecord(account).toModel()

    override suspend fun updateAccount(account: FinanceAccount): FinanceAccount = updateAccountRecord(account).toModel()

    override suspend fun deleteAccount(accountId: String) {
        try {
            delete("api/accounts/$accountId")
        } catch (error: ApiFailure.Http) {
            if (error.status != 404) throw error
        }
    }

    override suspend fun deleteTransaction(transaction: FinanceTransaction) = deleteTransaction(transaction.id)

    // verbs ------------------------------------------------------------------

    private suspend inline fun <reified T> get(path: String): T =
        request(
            path = path,
            method = HttpMethod.GET,
            body = null,
            deserializer = kotlinx.serialization.serializer<T>(),
        )

    private suspend inline fun <reified B, reified T> post(
        path: String,
        body: B,
    ): T =
        request(
            path = path,
            method = HttpMethod.POST,
            body = ApiJson.encodeToString(kotlinx.serialization.serializer<B>(), body),
            deserializer = kotlinx.serialization.serializer<T>(),
        )

    private suspend inline fun <reified B, reified T> put(
        path: String,
        body: B,
    ): T =
        request(
            path = path,
            method = HttpMethod.PUT,
            body = ApiJson.encodeToString(kotlinx.serialization.serializer<B>(), body),
            deserializer = kotlinx.serialization.serializer<T>(),
        )

    private suspend fun delete(path: String) {
        request<String?>(path, HttpMethod.DELETE, null, null)
    }

    internal enum class HttpMethod { GET, POST, PUT, DELETE }

    @PublishedApi
    internal suspend fun <T> request(
        path: String,
        method: HttpMethod,
        body: String?,
        deserializer: DeserializationStrategy<T>?,
    ): T {
        var attempt = 0
        while (true) {
            val request = buildRequest(path, method, body)
            val response = transport.execute(request)
            if (response.status in 200..299) {
                return decode(response.body, deserializer)
            }
            if (response.status == 401 && attempt == 0) {
                // the access token expired: refresh and retry exactly once
                attempt++
                refreshOrFail()
                continue
            }
            if (response.status == 401 || response.status == 403) {
                // the stored session is not accepted anymore: the app has to ask for the password
                auth.notifySessionExpired()
                throw AuthError.Unauthorized
            }
            throw ApiFailure.Http(response.status, response.body)
        }
    }

    private suspend fun refreshOrFail() {
        refreshMutex.withLock {
            try {
                auth.refresh()
            } catch (error: Throwable) {
                throw AuthError.RefreshFailed
            }
        }
    }

    private fun buildRequest(
        path: String,
        method: HttpMethod,
        body: String?,
    ): Request {
        val url = config.apiBaseUrl.trimEnd('/') + "/" + path.trimStart('/')
        val builder = Request.Builder().url(url)
        HttpTransport.bearer(auth.tokenForRequests())?.let { builder.header("Authorization", it) }
        when (method) {
            HttpMethod.GET -> builder.get()
            HttpMethod.POST -> builder.post(jsonBody(body))
            HttpMethod.PUT -> builder.put(jsonBody(body))
            HttpMethod.DELETE -> builder.delete()
        }
        return builder.build()
    }

    private fun jsonBody(body: String?): RequestBody = HttpTransport.jsonBody(body ?: "{}")

    @Suppress("UNCHECKED_CAST")
    private fun <T> decode(
        payload: String?,
        deserializer: DeserializationStrategy<T>?,
    ): T {
        if (deserializer == null) return Unit as T
        if (payload.isNullOrBlank()) {
            // an empty body is a valid answer for DELETE only
            return Unit as T
        }
        return try {
            ApiJson.decodeFromString(deserializer, payload)
        } catch (error: Exception) {
            throw ApiFailure.Decoding(error.message ?: "decoding failed")
        }
    }
}