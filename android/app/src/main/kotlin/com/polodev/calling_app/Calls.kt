package com.polodev.calling_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract.PhoneLookup
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.telecom.VideoProfile
import java.util.concurrent.Executors

/** Every call Android has handed to this app, and what can be done with them. */
@Suppress("DEPRECATION") // The replacements need newer Android versions than we support.
object Calls {
    private class Entry(val id: Int, val call: Call) {
        var name: String? = null
        var photo: ByteArray? = null
        val callback = object : Call.Callback() {
            override fun onStateChanged(call: Call, state: Int) = changed()
            override fun onDetailsChanged(call: Call, details: Call.Details) = changed()
            override fun onConferenceableCallsChanged(call: Call, others: MutableList<Call>) = changed()
            override fun onChildrenChanged(call: Call, children: MutableList<Call>) = changed()
            override fun onParentChanged(call: Call, parent: Call?) = changed()
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val lookups = Executors.newSingleThreadExecutor()
    private val entries = mutableListOf<Entry>()
    private var nextId = 1

    @SuppressLint("StaticFieldLeak") // Cleared when the service is destroyed.
    var service: CallService? = null

    /** Called on the main thread after anything changes. */
    val listeners = mutableSetOf<() -> Unit>()

    val any get() = entries.isNotEmpty()

    /** Set while a note is being written, so the call screen stays open. */
    var keepOpen = false
        set(value) {
            field = value
            changed()
        }

    /** Calls inside a conference are shown through the conference itself. */
    private val shown get() = entries.filter { it.call.parent == null }

    /** The call that matters most right now. */
    private val first: Entry?
        get() = shown.minByOrNull {
            when (it.call.state) {
                Call.STATE_RINGING, Call.STATE_SIMULATED_RINGING -> 0
                Call.STATE_SELECT_PHONE_ACCOUNT -> 1
                Call.STATE_DIALING, Call.STATE_CONNECTING, Call.STATE_PULLING_CALL -> 2
                Call.STATE_ACTIVE -> 3
                Call.STATE_HOLDING -> 4
                else -> 5
            }
        }

    val ringing get() = first?.let { stateName(it.call) == "ringing" } ?: false
    val firstTitle get() = first?.let { title(it) } ?: ""
    val firstConnectedAt get() = first?.call?.takeIf { it.state == Call.STATE_ACTIVE }?.details?.connectTimeMillis ?: 0L

    fun add(context: Context, call: Call) {
        val entry = Entry(nextId++, call)
        entries.add(entry)
        call.registerCallback(entry.callback, main)
        lookUp(context.applicationContext, entry)
        changed()
    }

    fun remove(call: Call) {
        entries.filter { it.call === call }.forEach { it.call.unregisterCallback(it.callback) }
        entries.removeAll { it.call === call }
        changed()
    }

    fun clear() {
        entries.forEach { it.call.unregisterCallback(it.callback) }
        entries.clear()
        changed()
    }

    fun changed() = listeners.toList().forEach { it() }

    // What the user can do.

    private fun find(id: Int) = entries.firstOrNull { it.id == id }?.call

    fun answer(id: Int) = find(id)?.answer(VideoProfile.STATE_AUDIO_ONLY)
    fun answerRinging() {
        entries.firstOrNull { stateName(it.call) == "ringing" }?.call?.answer(VideoProfile.STATE_AUDIO_ONLY)
    }

    /** Declines a ringing call, otherwise ends the current one. */
    fun hangUpFirst() = first?.let { hangUp(it.id) }

    fun hangUp(id: Int) {
        val call = find(id) ?: return
        if (stateName(call) == "ringing") call.reject(false, null) else call.disconnect()
    }

    fun hold(id: Int, on: Boolean) = find(id)?.let { if (on) it.hold() else it.unhold() }

    fun tone(id: Int, key: Char) {
        val call = find(id) ?: return
        call.playDtmfTone(key)
        main.postDelayed({ call.stopDtmfTone() }, 150)
    }

    fun merge(id: Int) {
        val call = find(id) ?: return
        val other = call.conferenceableCalls.firstOrNull()
        if (other != null) call.conference(other)
        else if (call.details.can(Call.Details.CAPABILITY_MERGE_CONFERENCE)) call.mergeConference()
    }

    fun chooseSim(context: Context, id: Int, index: Int, always: Boolean) {
        val sim = sims(context).getOrNull(index) ?: return
        find(id)?.phoneAccountSelected(sim, always)
    }

    // What the call screen shows.

    fun describe(context: Context): Map<String, Any?> {
        val audio = service?.callAudioState
        val sims = sims(context)
        return mapOf(
            "locked" to context.getSystemService(KeyguardManager::class.java).isKeyguardLocked,
            "muted" to (audio?.isMuted ?: false),
            "route" to (audio?.route ?: CallAudioState.ROUTE_EARPIECE),
            "routes" to (audio?.supportedRouteMask ?: CallAudioState.ROUTE_EARPIECE),
            "sims" to sims.map { simName(context, it) ?: "SIM" },
            "calls" to (listOfNotNull(first) + shown.filter { it !== first }).map {
                val d = it.call.details
                mapOf(
                    "id" to it.id,
                    "state" to stateName(it.call),
                    "number" to number(it.call),
                    "name" to if (isConference(it.call)) "Conference call" else it.name,
                    "photo" to it.photo,
                    "sim" to if (sims.size > 1) d.accountHandle?.let { h -> simName(context, h) } else null,
                    "connectedAt" to d.connectTimeMillis,
                    // Same moment the call log uses, so notes can be tied to the call.
                    "createdAt" to if (Build.VERSION.SDK_INT >= 26) d.creationTimeMillis else null,
                    "canHold" to d.can(Call.Details.CAPABILITY_HOLD),
                    "canMerge" to (it.call.conferenceableCalls.isNotEmpty() ||
                        d.can(Call.Details.CAPABILITY_MERGE_CONFERENCE)),
                )
            },
        )
    }

    private fun isConference(call: Call) =
        call.details.hasProperty(Call.Details.PROPERTY_CONFERENCE) && call.children.isNotEmpty()

    private fun number(call: Call) = call.details.handle?.schemeSpecificPart ?: ""

    private fun title(e: Entry): String {
        if (isConference(e.call)) return "Conference call"
        return e.name ?: number(e.call).ifEmpty { "Private number" }
    }

    private fun stateName(call: Call) = when (call.state) {
        Call.STATE_RINGING, Call.STATE_SIMULATED_RINGING -> "ringing"
        Call.STATE_SELECT_PHONE_ACCOUNT -> "chooseSim"
        Call.STATE_ACTIVE -> "active"
        Call.STATE_HOLDING -> "holding"
        Call.STATE_DISCONNECTING, Call.STATE_DISCONNECTED -> "ended"
        else -> "dialing"
    }

    private fun sims(context: Context): List<PhoneAccountHandle> = try {
        context.getSystemService(TelecomManager::class.java).callCapablePhoneAccounts
    } catch (e: SecurityException) {
        emptyList()
    }

    private fun simName(context: Context, handle: PhoneAccountHandle): String? = try {
        context.getSystemService(TelecomManager::class.java).getPhoneAccount(handle)?.label?.toString()
    } catch (e: SecurityException) {
        null
    }

    /** Finds the contact in the background, so a slow lookup never delays the ringing screen. */
    private fun lookUp(context: Context, entry: Entry) {
        val number = number(entry.call)
        if (number.isEmpty() ||
            context.checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED
        ) return
        lookups.execute {
            try {
                val uri = Uri.withAppendedPath(PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
                val columns = arrayOf(PhoneLookup.DISPLAY_NAME, PhoneLookup.PHOTO_URI)
                context.contentResolver.query(uri, columns, null, null, null)?.use { row ->
                    if (!row.moveToFirst()) return@use
                    val name = row.getString(0)
                    val photo = row.getString(1)?.let { p ->
                        runCatching {
                            context.contentResolver.openInputStream(Uri.parse(p))?.use { it.readBytes() }
                        }.getOrNull()
                    }
                    main.post {
                        entry.name = name
                        entry.photo = photo
                        changed()
                    }
                }
            } catch (e: RuntimeException) {
                // The number is still shown; only the name is missing.
            }
        }
    }
}
