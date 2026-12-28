package ph.budgetmates.app

import android.net.Uri
import android.os.Build
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

// The phone lock prompt needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    private var waiting: MethodChannel.Result? = null
    private var file: File? = null

    // The person picks the place, so the app needs no storage permission.
    private val saver =
        registerForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { place ->
            copy(place) { from, uri ->
                val out = contentResolver.openOutputStream(uri, "wt") ?: throw IOException("closed")
                out.use { to -> from.inputStream().use { it.copyTo(to) } }
            }
        }
    private val opener =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { place ->
            copy(place) { to, uri ->
                val input = contentResolver.openInputStream(uri) ?: throw IOException("closed")
                input.use { from -> to.outputStream().use { from.copyTo(it) } }
            }
        }

    /** Answers false when nothing was chosen. */
    private fun copy(place: Uri?, work: (File, Uri) -> Unit) {
        val result = waiting ?: return
        val local = file
        waiting = null
        if (place == null || local == null) {
            result.success(false)
            return
        }
        thread {
            val error = try {
                work(local, place)
                null
            } catch (e: Exception) {
                e
            }
            runOnUiThread {
                if (error == null) result.success(true) else result.error("copy", "The file could not be copied", null)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ph.budgetmates.app/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method == "hidePreview") {
                    hidePreview(call.arguments == true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ph.budgetmates.app/files")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                when (call.method) {
                    "save" -> start(result, path) { saver.launch(call.argument<String>("name") ?: "budgetmates.backup") }
                    "open" -> start(result, path) { opener.launch(arrayOf("*/*")) }
                    else -> result.notImplemented()
                }
            }
    }

    private fun start(result: MethodChannel.Result, path: String?, open: () -> Unit) {
        if (waiting != null || path == null) {
            result.error("busy", "Another file is open", null)
            return
        }
        waiting = result
        file = File(path)
        try {
            open()
        } catch (e: Exception) {
            waiting = null
            result.error("open", "No app can choose files", null)
        }
    }

    /** Keeps the plan out of the recent apps view. */
    private fun hidePreview(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            // Older phones can only do this by blocking screenshots too.
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
