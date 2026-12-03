package com.bearmoni.afina.data.importing

import android.content.Context
import android.net.Uri
import androidx.core.net.toUri
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Copies a document the system picker handed out into a file the parser can
 * read.
 *
 * The picker returns a `content://` uri with a permission that lasts for the
 * activity, while PDFBox needs a real file to open. The copy is written to the
 * cache directory under a name that keeps the extension, so the parser does not
 * have to care where the statement came from.
 */
object PickedDocuments {
    /**
     * writes the document at [uri] into the cache directory and returns the
     * copy
     *
     * The caller owns the returned file and may delete it once the statement is
     * parsed.
     */
    suspend fun copyToCache(
        context: Context,
        uri: String,
    ): File =
        withContext(Dispatchers.IO) {
            val parsed = uri.toUri()
            val name = displayName(context, parsed) ?: "statement.pdf"
            val target = File(context.cacheDir, "import-" + System.currentTimeMillis() + "-" + name)
            val input =
                context.contentResolver.openInputStream(parsed)
                    ?: throw IllegalArgumentException("cannot open " + uri)
            input.use { source ->
                target.outputStream().use { sink -> source.copyTo(sink) }
            }
            target
        }

    /** the name the picker shows for [uri], `null` when the provider hides it */
    private fun displayName(
        context: Context,
        uri: Uri,
    ): String? =
        runCatching {
            context.contentResolver
                .query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    val index = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else null
                }
        }.getOrNull()
}