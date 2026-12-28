package tw.futuremint.futuremint_app

import java.io.File
import java.io.IOException
import java.nio.charset.StandardCharsets

/** A separate cache directory exposes only files produced for the system share sheet. */
internal class ExportFileStore(cacheDirectory: File, private val now: () -> Long = System::currentTimeMillis) {
    private val directory = File(cacheDirectory, DIRECTORY)

    fun create(text: String): File {
        if (!directory.mkdirs() && !directory.isDirectory) throw IOException("Export cache unavailable")
        val file = File.createTempFile("futuremint-export-", ".json", directory)
        try {
            file.writeText(text, StandardCharsets.UTF_8)
            return file
        } catch (error: IOException) {
            file.delete()
            throw error
        }
    }

    fun removeExpired(remove: (File) -> Unit = { it.delete() }) {
        directory.listFiles()?.filter { it.isFile && hasExpired(it, now()) }?.forEach(remove)
    }

    companion object {
        const val DIRECTORY = "futuremint-exports"
        const val TTL_MS = 15 * 60 * 1000L

        fun hasExpired(file: File, now: Long): Boolean =
            file.lastModified() <= now - TTL_MS
    }
}
