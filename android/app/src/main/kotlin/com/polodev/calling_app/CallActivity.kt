package com.polodev.calling_app

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.telecom.CallAudioState
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Shows the Flutter call screen, also on top of the lock screen. */
@Suppress("DEPRECATION")
class CallActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private var nearEar: PowerManager.WakeLock? = null
    private val onChange: () -> Unit = { update() }
    private var waiting: WaitingScreen? = null
    private val close = Runnable { if (!Calls.any && !Calls.keepOpen) finishAndRemoveTask() }

    override fun provideFlutterEngine(context: Context): FlutterEngine = CallScreenEngine.get(context)

    override fun shouldDestroyEngineWithHost() = false

    /** The default mode hides the whole window, WaitingScreen included, until Flutter has drawn. */
    override fun getRenderMode() = RenderMode.texture

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        val power = getSystemService(PowerManager::class.java)
        if (power.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) {
            nearEar = power.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "NoteDial:call")
        }
        answerIfAsked(intent)
        waiting = WaitingScreen(this).also {
            addContentView(it, ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
        Calls.listeners.add(onChange)
        update()
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        matchSystemBars()
        waiting?.let { (it.parent as? ViewGroup)?.removeView(it) }
        waiting = null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        answerIfAsked(intent)
    }

    private fun answerIfAsked(intent: Intent) {
        if (intent.action != ANSWER) return
        intent.action = null // Not again if Android recreates the screen.
        Calls.answerRinging()
    }

    /** Flutter only sets this once, which is before this screen exists. */
    private fun matchSystemBars() {
        val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = night != Configuration.UI_MODE_NIGHT_YES
            isAppearanceLightNavigationBars = isAppearanceLightStatusBars
        }
    }

    override fun onStart() {
        super.onStart()
        matchSystemBars()
        visible = true
        Calls.changed()
    }

    override fun onStop() {
        super.onStop()
        visible = false
        Calls.changed()
    }

    override fun onDestroy() {
        Calls.listeners.remove(onChange)
        main.removeCallbacks(close)
        setNearEar(false)
        super.onDestroy()
    }

    /** Back leaves the call running; the notification brings it back. */
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }

    private fun update() {
        waiting?.update()
        main.removeCallbacks(close)
        // Leaves "Call ended" on the screen for a moment.
        if (!Calls.any && !Calls.keepOpen) main.postDelayed(close, 1200)

        val atEar = Calls.service?.callAudioState?.route == CallAudioState.ROUTE_EARPIECE
        setNearEar(visible && Calls.any && !Calls.ringing && atEar)
        val awake = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (Calls.ringing) window.addFlags(awake) else window.clearFlags(awake)
    }

    /** Turns the screen off while the phone is held to the ear. */
    @SuppressLint("WakelockTimeout") // Released when the call or this screen ends.
    private fun setNearEar(on: Boolean) {
        val lock = nearEar ?: return
        if (on && !lock.isHeld) lock.acquire()
        if (!on && lock.isHeld) lock.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY)
    }

    companion object {
        const val ANSWER = "com.polodev.calling_app.ANSWER"
        var visible = false
            private set
    }
}

/** A Flutter engine that runs only the call screen, kept ready between calls. */
object CallScreenEngine {
    @SuppressLint("StaticFieldLeak") // Built with the application context.
    private var engine: FlutterEngine? = null

    fun get(context: Context): FlutterEngine = engine ?: create(context.applicationContext).also { engine = it }

    private fun create(context: Context): FlutterEngine {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationComplete(context, null)
        val engine = FlutterEngine(context)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "notedial/calls")
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<Int>("id") ?: 0
            when (call.method) {
                "state" -> {
                    result.success(Calls.describe(context))
                    return@setMethodCallHandler
                }
                "answer" -> Calls.answer(id)
                "hangUp" -> Calls.hangUp(id)
                "hold" -> Calls.hold(id, call.argument<Boolean>("on") == true)
                "tone" -> call.argument<String>("key")?.firstOrNull()?.let { Calls.tone(id, it) }
                "merge" -> Calls.merge(id)
                "keepOpen" -> Calls.keepOpen = call.argument<Boolean>("on") == true
                "chooseSim" ->
                    Calls.chooseSim(context, id, call.argument<Int>("index") ?: 0, call.argument<Boolean>("always") == true)
                "mute" -> Calls.service?.setMuted(call.argument<Boolean>("on") == true)
                "route" -> Calls.service?.setAudioRoute(call.argument<Int>("route") ?: 0)
                "addCall" -> context.startActivity(
                    Intent(Intent.ACTION_DIAL).setClass(context, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            result.success(null)
        }
        Calls.listeners.add { channel.invokeMethod("state", Calls.describe(context)) }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "callMain"),
        )
        return engine
    }
}
