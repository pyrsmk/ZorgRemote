package app.zorg_remote

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

private const val PICK_IMAGES = 1
private const val PICK_FILES = 2

class MainActivity : FlutterActivity() {
    private var files: MethodChannel? = null
    private var picking: MethodChannel.Result? = null
    private val shared = mutableListOf<Map<String, String>>()
    private var sharedListened = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.zorg_remote/files")
        files = channel
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "pickImages" -> pick(PICK_IMAGES, result)
                    "pickFiles" -> pick(PICK_FILES, result)
                    "takeShared" -> {
                        sharedListened = true
                        result.success(shared.toList())
                        shared.clear()
                    }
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
                    "openLink" -> result.success(openLink(Uri.parse(call.argument<String>("url")!!)))
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("files", error.message, null)
            }
        }
        receiveShared(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receiveShared(intent)
    }

    private fun pick(request: Int, result: MethodChannel.Result) {
        picking?.success(emptyList<Map<String, String>>())
        picking = result
        val intent = if (request == PICK_IMAGES && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES)
                .setType("image/*")
                .putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, MediaStore.getPickImagesMaxLimit())
        } else if (request == PICK_IMAGES) {
            Intent(Intent.ACTION_GET_CONTENT)
                .setType("image/*")
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("*/*")
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        startActivityForResult(intent, request)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_IMAGES && requestCode != PICK_FILES) return
        val result = picking ?: return
        picking = null
        val uris = if (resultCode == RESULT_OK && data != null) urisOf(data) else emptyList()
        copied(uris) { copies -> result.success(copies) }
    }

    private fun receiveShared(intent: Intent?) {
        val uris = when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(streamOf(intent))
            Intent.ACTION_SEND_MULTIPLE -> streamsOf(intent)
            else -> return
        }
        intent.action = null
        copied(uris) { copies ->
            if (copies.isEmpty()) return@copied
            if (sharedListened) files?.invokeMethod("shared", copies) else shared.addAll(copies)
        }
    }

    private fun urisOf(data: Intent): List<Uri> {
        val clip = data.clipData ?: return listOfNotNull(data.data)
        return (0 until clip.itemCount).map { clip.getItemAt(it).uri }
    }

    @Suppress("DEPRECATION")
    private fun streamOf(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    @Suppress("DEPRECATION")
    private fun streamsOf(intent: Intent): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }.orEmpty()

    private fun copied(uris: List<Uri>, then: (List<Map<String, String>>) -> Unit) {
        Thread {
            val copies = uris.mapNotNull { uri ->
                try {
                    copy(uri)
                } catch (_: Exception) {
                    null
                }
            }
            runOnUiThread { then(copies) }
        }.start()
    }

    private fun copy(uri: Uri): Map<String, String> {
        val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
            ?: uri.lastPathSegment?.substringAfterLast('/')
            ?: "file"
        val target = File(File(cacheDir, "outgoing/${UUID.randomUUID()}").apply { mkdirs() }, name)
        contentResolver.openInputStream(uri)!!.use { input ->
            target.outputStream().use { input.copyTo(it) }
        }
        return mapOf(
            "path" to target.path,
            "name" to name,
            "mime" to (contentResolver.getType(uri) ?: "application/octet-stream"),
        )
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

    private fun openLink(url: Uri): Boolean =
        try {
            startActivity(Intent(Intent.ACTION_VIEW, url))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }

    private fun shared(file: File): Uri = FileProvider.getUriForFile(this, "$packageName.files", file)
}
