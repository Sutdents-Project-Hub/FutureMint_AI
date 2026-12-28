package tw.futuremint.futuremint_app

import android.net.Uri
import android.os.ParcelFileDescriptor
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileNotFoundException

class ExportFileProvider : FileProvider() {
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val directory = File(requireNotNull(context).cacheDir, ExportFileStore.DIRECTORY)
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        val file = File(directory, name)
        if (mode != "r" || file.parentFile != directory || !file.isFile ||
            ExportFileStore.hasExpired(file, System.currentTimeMillis())) {
            throw FileNotFoundException()
        }
        return super.openFile(uri, mode) ?: throw FileNotFoundException()
    }
}
