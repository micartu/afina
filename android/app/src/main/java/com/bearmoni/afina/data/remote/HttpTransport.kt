package com.bearmoni.afina.data.remote

import kotlinx.coroutines.suspendCancellableCoroutine
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

/**
 * Thin coroutine wrapper around OkHttp: performs a request and hands back the
 * status code plus the raw payload. `null` payload means an empty (204) body.
 */
open class HttpTransport(
    val client: OkHttpClient = defaultClient()
) {
    data class Response(val status: Int, val body: String?)

    suspend fun execute(request: Request): Response = suspendCancellableCoroutine { continuation ->
        val call = client.newCall(request)
        continuation.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                if (continuation.isActive) {
                    continuation.resumeWith(Result.failure(ApiFailure.Transport(e.message ?: "IO error")))
                }
            }

            override fun onResponse(call: Call, response: okhttp3.Response) {
                response.use {
                    val text = try {
                        it.body.string().takeIf { body -> body.isNotEmpty() }
                    } catch (e: IOException) {
                        null
                    }
                    if (continuation.isActive) {
                        continuation.resume(Response(it.code, text))
                    }
                }
            }
        })
    }

    companion object {
        val JSON_MEDIA = "application/json; charset=utf-8".toMediaType()
        val FORM_MEDIA = "application/x-www-form-urlencoded; charset=utf-8".toMediaType()

        fun defaultClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(20, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .retryOnConnectionFailure(true)
            .build()

        fun jsonBody(json: String) = json.toRequestBody(JSON_MEDIA)

        fun formBody(form: String) = form.toRequestBody(FORM_MEDIA)

        fun bearer(token: String?) = token?.let { "Bearer $it" }
    }
}
