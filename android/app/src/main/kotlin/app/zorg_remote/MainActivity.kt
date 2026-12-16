package app.zorg_remote

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.zorg_remote/files")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "install" -> result.success(install(File(call.argument<String>("path")!!)))
                        "saveToDownloads" -> result.success(
                            saveToDownloads(
                                File(call.argument<String>("path")!!),
                                call.argument<String>("name")!!,
                                call.argument<String>("mime")!!,
                            ).toString()
                        )
                        "open" -> result.success(
                            open(Uri.parse(call.argument<String>("uri")!!), call.argument<String>("mime")!!)
                        )
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("files", error.message, null)
                }
            }
    }

    private fun install(file: File): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            )
            return false
        }
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(shared(file), "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        return true
    }

    private fun saveToDownloads(file: File, name: String, mime: String): Uri {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)!!
            contentResolver.openOutputStream(uri)!!.use { output ->
                file.inputStream().use { it.copyTo(output) }
            }
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return uri
        }
        val target = File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), name)
        file.copyTo(target, overwrite = true)
        return shared(target)
    }

    private fun open(uri: Uri, mime: String): Boolean {
        val types = if (mime.startsWith("text/")) listOf(mime, "text/plain") else listOf(mime)
        val view = types
            .map { type ->
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, type)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            .firstOrNull { packageManager.queryIntentActivities(it, 0).isNotEmpty() }
            ?: return false
        return try {
            startActivity(Intent.createChooser(view, null))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    private fun shared(file: File): Uri = FileProvider.getUriForFile(this, "$packageName.files", file)
}
