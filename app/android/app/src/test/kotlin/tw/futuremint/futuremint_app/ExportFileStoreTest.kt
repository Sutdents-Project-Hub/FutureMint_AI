package tw.futuremint.futuremint_app

import java.io.File
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class ExportFileStoreTest {
    @get:Rule val temporary = TemporaryFolder()

    @Test fun writesUniqueUtf8JsonFilesUnderTheExportRoot() {
        val store = ExportFileStore(temporary.root)
        val text = """{"說明":"訂閱 💰"}"""
        val first = store.create(text)
        val second = store.create(text)

        assertNotEquals(first, second)
        assertEquals("json", first.extension)
        assertEquals(File(temporary.root, ExportFileStore.DIRECTORY), first.parentFile)
        assertEquals(text, first.readText(Charsets.UTF_8))
    }

    @Test fun expiresOnlyFilesAtOrBeyondTheirDeadline() {
        val now = 2 * ExportFileStore.TTL_MS
        val store = ExportFileStore(temporary.root) { now }
        val old = store.create("{}")
        val recent = store.create("{}")
        val unrelated = File(temporary.root, "unrelated").apply { writeText("preserve") }
        assertTrue(old.setLastModified(now - ExportFileStore.TTL_MS))
        assertTrue(recent.setLastModified(now - ExportFileStore.TTL_MS + 1000))
        assertTrue(unrelated.setLastModified(now - ExportFileStore.TTL_MS))

        store.removeExpired()

        assertFalse(old.exists())
        assertTrue(recent.exists())
        assertTrue(unrelated.exists())
    }

    @Test(expected = IOException::class)
    fun failsWhenTheExportDirectoryCannotBeCreated() {
        File(temporary.root, ExportFileStore.DIRECTORY).writeText("occupied")
        ExportFileStore(temporary.root).create("{}")
    }
}
