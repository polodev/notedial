package com.polodev.calling_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import androidx.core.app.NotificationCompat
import androidx.core.app.Person

/** Android binds this for every call while NoteDial is the default phone app. */
@Suppress("DEPRECATION")
class CallService : InCallService() {
    private val onChange: () -> Unit = { updateNotification() }

    override fun onCreate() {
        super.onCreate()
        Calls.service = this
        Calls.listeners.add(onChange)
        notifications.apply {
            // Android itself plays the ringtone, so the notification stays silent.
            if (Build.VERSION.SDK_INT >= 26) {
                createNotificationChannel(
                    NotificationChannel(RINGING, "Incoming calls", NotificationManager.IMPORTANCE_HIGH).apply {
                        setSound(null, null)
                        enableVibration(false)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    },
                )
                createNotificationChannel(
                    NotificationChannel(ONGOING, "Current call", NotificationManager.IMPORTANCE_LOW),
                )
            }
        }
    }

    override fun onDestroy() {
        Calls.clear()
        Calls.listeners.remove(onChange)
        if (Calls.service === this) Calls.service = null
        notifications.cancel(ID)
        super.onDestroy()
    }

    override fun onCallAdded(call: Call) {
        Calls.add(this, call)
        // Warm up the call screen while the phone starts ringing.
        CallScreenEngine.get(this)
        if (!Calls.ringing || !canShowRingingNotification()) showCallScreen(this)
    }

    override fun onCallRemoved(call: Call) = Calls.remove(call)

    override fun onCallAudioStateChanged(state: CallAudioState?) = Calls.changed()

    override fun onBringToForeground(showDialpad: Boolean) = showCallScreen(this)

    private val notifications get() = getSystemService(NotificationManager::class.java)

    /** Without this, an incoming call would ring with nothing on the screen. */
    private fun canShowRingingNotification(): Boolean {
        if (!notifications.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26 &&
            notifications.getNotificationChannel(RINGING)?.importance != NotificationManager.IMPORTANCE_HIGH
        ) return false
        return Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()
    }

    private fun updateNotification() {
        if (!Calls.any) {
            notifications.cancel(ID)
            return
        }
        val open = PendingIntent.getActivity(this, 1, callScreen(this), FLAGS)
        val answer = PendingIntent.getActivity(
            this, 2, callScreen(this).setAction(CallActivity.ANSWER), FLAGS,
        )
        val hangUp = PendingIntent.getBroadcast(this, 3, Intent(this, HangUpReceiver::class.java), FLAGS)
        val caller = Person.Builder().setName(Calls.firstTitle).setImportant(true).build()

        val builder = if (Calls.ringing && !CallActivity.visible) {
            NotificationCompat.Builder(this, RINGING)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, hangUp, answer))
                .setContentText("Incoming call")
                .setFullScreenIntent(open, true)
        } else {
            val since = Calls.firstConnectedAt
            NotificationCompat.Builder(this, ONGOING)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setContentTitle(Calls.firstTitle)
                .setContentText(if (Calls.ringing) "Incoming call" else "Current call")
                .setShowWhen(since > 0).setWhen(since).setUsesChronometer(since > 0)
                .addAction(0, if (Calls.ringing) "Decline" else "Hang up", hangUp)
        }
        notifications.notify(
            ID,
            builder.setSmallIcon(R.drawable.ic_call)
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setContentIntent(open)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .build(),
        )
    }

    companion object {
        private const val RINGING = "ringing"
        private const val ONGOING = "ongoing"
        private const val ID = 1
        private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        fun callScreen(context: Context): Intent = Intent(context, CallActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)

        fun showCallScreen(context: Context) = context.startActivity(callScreen(context))
    }
}

/** The Decline / Hang up button on the notification. */
class HangUpReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Calls.hangUpFirst()
    }
}
