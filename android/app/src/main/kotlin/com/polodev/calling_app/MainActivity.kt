package com.polodev.calling_app

import android.app.role.RoleManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.Settings
import android.telecom.TelecomManager
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var asking: MethodChannel.Result? = null
    private var askedAt = 0L
    private var toDial: String? = null
    private val notesFile = NotesFile(this)
    private val onCalls: () -> Unit = { channel?.invokeMethod("inCall", Calls.any) }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Only for a fresh start, not when Android recreates the screen.
        if (savedInstanceState == null) toDial = numberIn(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notedial/phone").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPhoneApp" -> result.success(isPhoneApp())
                    "becomePhoneApp" -> becomePhoneApp(result)
                    "takeDialRequest" -> {
                        result.success(toDial)
                        toDial = null
                    }
                    "saveFile" ->
                        notesFile.save(call.argument("name")!!, call.argument("text")!!, result)
                    "openFile" -> notesFile.open(result)
                    "openApp" ->
                        openApp(call.argument("package")!!, call.argument("message")!!, result)
                    "inCall" -> result.success(Calls.any)
                    "showCall" -> {
                        if (Calls.any) CallService.showCallScreen(this@MainActivity)
                        result.success(null)
                    }
                    "call" -> try {
                        val uri = Uri.fromParts("tel", call.argument<String>("number"), null)
                        getSystemService(TelecomManager::class.java).placeCall(uri, Bundle())
                        result.success(null)
                    } catch (e: SecurityException) {
                        result.error("denied", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        Calls.listeners.add(onCalls)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        Calls.listeners.remove(onCalls)
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        numberIn(intent)?.let { channel?.invokeMethod("dial", it) }
    }

    /** A number another app wants typed on the keypad, "" for just the keypad. */
    private fun numberIn(intent: Intent?): String? = when {
        intent?.action == Intent.ACTION_DIAL -> intent.data?.schemeSpecificPart ?: ""
        intent?.action == Intent.ACTION_VIEW && intent.data?.scheme == "tel" -> intent.data?.schemeSpecificPart
        else -> null
    }

    /**
     * Opens another app's first screen, with [message] shown on top of it.
     * The screen has to be named: Android refuses a plain "main screen of this
     * app" request for apps such as WeChat, even when they are installed.
     */
    private fun openApp(app: String, message: String, result: MethodChannel.Result) {
        // Some phones sold in China hide which apps are installed.
        val intent = packageManager.getLaunchIntentForPackage(app)
            ?: MAIN_SCREENS[app]?.let {
                Intent(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .setClassName(app, it)
            }
        // Start from the first screen, where the search is, not the last open chat.
        intent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        try {
            startActivity(intent ?: throw ActivityNotFoundException(app))
            Toast.makeText(applicationContext, message, Toast.LENGTH_LONG).show()
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("missing", e.message, null)
        }
    }

    private fun isPhoneApp() =
        getSystemService(TelecomManager::class.java).defaultDialerPackage == packageName

    private fun becomePhoneApp(result: MethodChannel.Result) {
        if (isPhoneApp()) return result.success(true)
        asking?.success(false)
        asking = result
        askedAt = SystemClock.elapsedRealtime()
        val intent = if (Build.VERSION.SDK_INT >= 29) {
            getSystemService(RoleManager::class.java).createRequestRoleIntent(RoleManager.ROLE_DIALER)
        } else {
            Intent(TelecomManager.ACTION_CHANGE_DEFAULT_DIALER)
                .putExtra(TelecomManager.EXTRA_CHANGE_DEFAULT_DIALER_PACKAGE_NAME, packageName)
        }
        startActivityForResult(intent, ASK)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (notesFile.onResult(requestCode, resultCode, data) || requestCode != ASK) return
        // Android stops showing the question after it was refused twice.
        val neverShown = SystemClock.elapsedRealtime() - askedAt < 700
        if (!isPhoneApp() && neverShown) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS))
            } catch (e: ActivityNotFoundException) {
                // Nothing more to offer on this phone.
            }
        }
        asking?.success(isPhoneApp())
        asking = null
    }

    private companion object {
        const val ASK = 4201
        val MAIN_SCREENS = mapOf("com.tencent.mm" to "com.tencent.mm.ui.LauncherUI")
    }
}
