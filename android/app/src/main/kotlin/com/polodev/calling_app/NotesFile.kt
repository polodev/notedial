package com.polodev.calling_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import kotlin.concurrent.thread

/** Saves and opens the notes file through Android's own file picker, which needs no permission. */
class NotesFile(private val activity: Activity) {
    private var waiting: MethodChannel.Result? = null

    // On disk, because Android may close the app while the picker is open.
    private val draft get() = File(activity.cacheDir, "export.json")

    fun save(name: String, text: String, result: MethodChannel.Result) {
        try {
            draft.writeText(text)
        } catch (e: IOException) {
            return result.error("file", e.message, null)
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .setType("application/json")
            .putExtra(Intent.EXTRA_TITLE, name)
        pick(intent, SAVE, result)
    }

    // Any type, because some file apps don't know .json.
    fun open(result: MethodChannel.Result) =
        pick(Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), OPEN, result)

    private fun pick(intent: Intent, code: Int, result: MethodChannel.Result) {
        waiting?.success(null)
        waiting = result
        try {
            activity.startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), code)
        } catch (e: ActivityNotFoundException) {
            waiting = null
            result.error("no_picker", e.message, null)
        }
    }

    /** True if the answer was for this class. */
    fun onResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != SAVE && code != OPEN) return false
        val result = waiting
        waiting = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            draft.delete()
            result?.success(null)
            return true
        }
        // Off the main thread: the file may be on a cloud drive.
        thread {
            val answer = runCatching { if (code == SAVE) write(uri) else read(uri) }
            activity.runOnUiThread {
                answer.fold(
                    { result?.success(it) },
                    { result?.error("file", it.message, null) },
                )
            }
        }
        return true
    }

    private fun write(uri: Uri): Boolean {
        val text = draft.readBytes()
        val out = activity.contentResolver.openOutputStream(uri, "wt") ?: throw IOException("no file")
        out.use { it.write(text) }
        draft.delete()
        return true
    }

    private fun read(uri: Uri): String {
        val input = activity.contentResolver.openInputStream(uri) ?: throw IOException("no file")
        return input.use {
            val bytes = it.readUpTo(MAX_BYTES + 1)
            // Far more than any notes file; a video picked by mistake would fill the memory.
            if (bytes.size > MAX_BYTES) "" else String(bytes, Charsets.UTF_8)
        }
    }

    private fun InputStream.readUpTo(limit: Int): ByteArray {
        val all = ByteArrayOutputStream()
        val part = ByteArray(64 * 1024)
        while (all.size() < limit) {
            val n = read(part)
            if (n < 0) break
            all.write(part, 0, n)
        }
        return all.toByteArray()
    }

    private companion object {
        const val SAVE = 4202
        const val OPEN = 4203
        const val MAX_BYTES = 20 * 1024 * 1024
    }
}
