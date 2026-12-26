package org.ashfold.ashfold

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "pickPdfs") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingPick != null) {
                    result.error("busy", "File picker is already active", null)
                    return@setMethodCallHandler
                }
                pendingPick = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/pdf"
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                try {
                    startActivityForResult(intent, PICK_PDF)
                } catch (e: Exception) {
                    pendingPick = null
                    result.error("picker_unavailable", e.message, null)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_PDF) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val callback = pendingPick ?: return
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            callback.success(emptyList<String>())
            return
        }
        val uris = mutableListOf<Uri>()
        data.data?.let(uris::add)
        data.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i)?.uri?.let(uris::add)
            }
        }
        if (uris.isEmpty()) {
            callback.success(emptyList<String>())
            return
        }
        val resolver = applicationContext.contentResolver
        val baseCache = applicationContext.cacheDir
        io.execute {
            val copied = mutableListOf<String>()
            try {
                for ((index, uri) in uris.withIndex()) {
                    val dir = File(baseCache, "pick-${System.nanoTime()}-$index").apply { mkdirs() }
                    val target = File(dir, safeDisplayName(uri))
                    resolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            val buffer = ByteArray(64 * 1024)
                            while (true) {
                                val read = input.read(buffer)
                                if (read < 0) break
                                output.write(buffer, 0, read)
                            }
                            output.flush()
                        }
                    } ?: throw IllegalStateException("Cannot open selected PDF stream")
                    copied.add(target.absolutePath)
                }
                runOnUiThread { callback.success(copied) }
            } catch (e: Exception) {
                for (path in copied) {
                    File(path).parentFile?.deleteRecursively()
                }
                runOnUiThread { callback.error("io_error", e.message, null) }
            }
        }
    }

    private fun safeDisplayName(uri: Uri): String {
        var raw: String? = null
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst() && cursor.columnCount > 0) {
                    raw = cursor.getString(0)
                }
            }
        val cleaned = (raw ?: uri.lastPathSegment ?: "paper.pdf")
            .trimEnd('/')
            .substringAfterLast('/')
            .replace("..", "_")
            .replace(Regex("[\\\\/:*?\"<>|\\u0000]"), "_")
            .trim()
        if (cleaned.isEmpty()) return "paper.pdf"
        return if (cleaned.endsWith(".pdf", ignoreCase = true)) cleaned else "$cleaned.pdf"
    }

    override fun onDestroy() {
        pendingPick = null
        io.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "org.ashfold.ashfold/files"
        const val PICK_PDF = 4107
    }
}
