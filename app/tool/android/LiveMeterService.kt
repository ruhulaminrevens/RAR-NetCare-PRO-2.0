package com.ruhulaminrevens.netcare_pro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import java.net.InetSocketAddress
import java.net.Socket
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Today's bytes and the meter's on/off choice, kept on the device only. */
class LiveUsageStore private constructor(context: Context) {
    companion object {
        @Volatile
        private var shared: LiveUsageStore? = null

        /** One store per app process, so the app and the service see the same count. */
        fun get(context: Context): LiveUsageStore = shared ?: synchronized(this) {
            shared ?: LiveUsageStore(context.applicationContext).also { shared = it }
        }
    }

    private val prefs = context.getSharedPreferences("netcare_live_meter", Context.MODE_PRIVATE)
    private var day = prefs.getString("day", "") ?: ""
    var down = prefs.getLong("down", 0L)
        private set
    var up = prefs.getLong("up", 0L)
        private set
    private var unsaved = 0

    var enabled: Boolean
        get() = prefs.getBoolean("enabled", false)
        set(value) {
            prefs.edit().putBoolean("enabled", value).apply()
        }

    var bangla: Boolean
        get() = prefs.getBoolean("bangla", false)
        set(value) {
            prefs.edit().putBoolean("bangla", value).apply()
        }

    private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    /** Starts a fresh count at local midnight. */
    fun rollDay() {
        val now = today()
        if (now != day) {
            day = now
            down = 0L
            up = 0L
            flush()
        }
    }

    fun add(received: Long, sent: Long) {
        rollDay()
        down += received
        up += sent
        unsaved += 1
        if (unsaved >= 15) flush()
    }

    fun flush() {
        unsaved = 0
        prefs.edit().putString("day", day).putLong("down", down).putLong("up", up).apply()
    }
}

/**
 * A light ping: the time one TCP handshake to a public resolver takes, kept
 * for the last [size] tries. A handshake that does not finish counts as lost.
 * A plain ICMP ping is not open to apps, so this stands in for it.
 */
class LatencyWindow(private val size: Int = 20) {
    private val hosts = arrayOf("1.1.1.1", "8.8.8.8")
    private val results = ArrayList<Double?>()
    private var host = 0
    private var missesInRow = 0

    @Synchronized
    fun target(): String = hosts[host]

    @Synchronized
    fun add(millis: Double?) {
        results.add(millis)
        if (results.size > size) results.removeAt(0)
        if (millis == null) {
            missesInRow += 1
            // A network that blocks one resolver should not read as 100% loss.
            if (missesInRow >= 5) {
                host = (host + 1) % hosts.size
                missesInRow = 0
                results.clear()
            }
        } else {
            missesInRow = 0
        }
    }

    @Synchronized
    fun reset() {
        results.clear()
        missesInRow = 0
    }

    /** The middle of the last five answers. */
    @Synchronized
    fun ping(): Double? {
        val answered = results.filterNotNull()
        if (answered.isEmpty()) return null
        val recent = answered.takeLast(5).sorted()
        return recent[recent.size / 2]
    }

    /** Lost tries in percent, once three have run. */
    @Synchronized
    fun loss(): Double? {
        if (results.size < 3) return null
        return results.count { it == null } * 100.0 / results.size
    }
}

/**
 * Keeps an ongoing notification with the live download and upload speed,
 * whether the connection is active, and today's total data.
 */
class LiveMeterService : Service() {
    companion object {
        const val CHANNEL = "netcare_live_meter"
        const val NOTE_ID = 4107
        const val ACTION_STOP = "com.ruhulaminrevens.netcare_pro.LIVE_METER_STOP"

        @Volatile
        var running = false
            private set

        fun start(context: Context) {
            val intent = Intent(context, LiveMeterService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
            else context.startService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LiveMeterService::class.java))
        }

        /** 1536 -> "1.5 KB", using 1024 steps like the phone's own data screen. */
        fun bytes(value: Double): String {
            val units = arrayOf("B", "KB", "MB", "GB", "TB")
            var amount = value
            var unit = 0
            while (amount >= 1000 && unit < units.size - 1) {
                amount /= 1024
                unit += 1
            }
            val digits = if (unit == 0 || amount >= 100) 0 else if (amount >= 10) 1 else 2
            return String.format(Locale.US, "%.${digits}f %s", amount, units[unit])
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var usage: LiveUsageStore
    private var lastDown = -1L
    private var lastUp = -1L
    private var lastAt = 0L
    private val latency = LatencyWindow()
    private val prober: ExecutorService = Executors.newSingleThreadExecutor()
    private val probing = AtomicBoolean(false)
    private var ticks = 0L
    private var lastLink = ""
    // What the notification shows now; an unchanged second is not re-posted.
    private var shown = ""
    private val tick = object : Runnable {
        override fun run() {
            sample()
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        usage = LiveUsageStore.get(this)
        usage.rollDay()
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(
                CHANNEL,
                if (usage.bangla) "লাইভ স্পিড" else "Live speed",
                NotificationManager.IMPORTANCE_LOW,
            )
            channel.setShowBadge(false)
            channel.description = if (usage.bangla) {
                "ডাউনলোড, আপলোড, পিং আর আজকের মোট ডেটা"
            } else {
                "Download, upload, ping and today's total data"
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            usage.enabled = false
            stopSelf()
            return START_NOT_STICKY
        }
        val (online, status) = link()
        val first = build(0.0, 0.0, online, status)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTE_ID, first, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTE_ID, first)
        }
        if (!running) {
            running = true
            lastDown = -1L
            lastUp = -1L
            handler.post(tick)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacks(tick)
        prober.shutdownNow()
        usage.flush()
        super.onDestroy()
    }

    private fun sample() {
        val received = TrafficStats.getTotalRxBytes()
        val sent = TrafficStats.getTotalTxBytes()
        val now = SystemClock.elapsedRealtime()
        var down = 0.0
        var up = 0.0
        if (received >= 0 && sent >= 0) {
            if (lastDown >= 0 && lastUp >= 0) {
                // Counters restart from zero after a reboot or a radio reset.
                val newDown = if (received >= lastDown) received - lastDown else received
                val newUp = if (sent >= lastUp) sent - lastUp else sent
                val seconds = ((now - lastAt).coerceAtLeast(1L)) / 1000.0
                down = newDown / seconds
                up = newUp / seconds
                usage.add(newDown, newUp)
            }
            lastDown = received
            lastUp = sent
            lastAt = now
        }
        val screenOn = getSystemService(PowerManager::class.java)?.isInteractive != false
        if (!screenOn) return
        val (online, status) = link()
        // A new or lost connection starts a fresh ping window.
        if (status != lastLink) {
            latency.reset()
            lastLink = status
        }
        ticks += 1
        // One small handshake every five seconds, only while the screen is on.
        if (online && ticks % 5 == 1L) probe()
        runCatching {
            val note = build(down, up, online, status)
            val key = note.extras.let {
                "${it.getCharSequence(Notification.EXTRA_TITLE)}|" +
                    "${it.getCharSequence(Notification.EXTRA_TEXT)}|" +
                    "${it.getCharSequence(Notification.EXTRA_BIG_TEXT)}"
            }
            if (key != shown) {
                getSystemService(NotificationManager::class.java).notify(NOTE_ID, note)
                shown = key
            }
        }
    }

    private fun probe() {
        if (!probing.compareAndSet(false, true)) return
        val started = runCatching {
            prober.execute {
                val host = latency.target()
                val begin = SystemClock.elapsedRealtimeNanos()
                val took = runCatching {
                    Socket().use { it.connect(InetSocketAddress(host, 443), 1500) }
                    (SystemClock.elapsedRealtimeNanos() - begin) / 1_000_000.0
                }.getOrNull()
                latency.add(took)
                probing.set(false)
            }
        }
        if (started.isFailure) probing.set(false)
    }

    private fun pingText(millis: Double?): String =
        if (millis == null) "–" else "${Math.round(millis)} ms"

    private fun lossText(percent: Double?): String =
        if (percent == null) "–" else "${Math.round(percent)}%"

    private fun link(): Pair<Boolean, String> {
        val bangla = usage.bangla
        val manager = getSystemService(ConnectivityManager::class.java)
        val network = manager?.activeNetwork
        val caps = network?.let { manager?.getNetworkCapabilities(it) }
            ?: return false to if (bangla) "অফলাইন" else "Offline"
        val kind = when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "Wi-Fi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ->
                if (bangla) "মোবাইল ডেটা" else "Mobile data"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "Ethernet"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) -> "VPN"
            else -> if (bangla) "সংযুক্ত" else "Connected"
        }
        val online = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        val state = if (online) {
            if (bangla) "সক্রিয়" else "Active"
        } else {
            if (bangla) "ইন্টারনেট নেই" else "No internet"
        }
        return online to "$kind · $state"
    }

    /** The status bar shows the download speed as a tiny two-line number. */
    private fun speedIcon(down: Double): Icon? = runCatching {
        val perSecond = bytes(down).split(" ")
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textAlign = Paint.Align.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val number = perSecond.first().let { if (it.length > 4) it.substringBefore('.') else it }
        paint.textSize = if (number.length >= 4) 44f else 54f
        canvas.drawText(number, size / 2f, 54f, paint)
        paint.textSize = 34f
        canvas.drawText("${perSecond.last()}/s", size / 2f, 92f, paint)
        Icon.createWithBitmap(bitmap)
    }.getOrNull()

    private fun build(down: Double, up: Double, online: Boolean, status: String): Notification {
        val bangla = usage.bangla
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_LOW)
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, LiveMeterService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val total = bytes((usage.down + usage.up).toDouble())
        val todayLabel = if (bangla) "আজ" else "Today"
        val detail = if (bangla) {
            "আজ ডাউনলোড ${bytes(usage.down.toDouble())} · আপলোড ${bytes(usage.up.toDouble())}"
        } else {
            "Today download ${bytes(usage.down.toDouble())} · upload ${bytes(usage.up.toDouble())}"
        }
        val icon = if (online) speedIcon(down) else null
        if (icon != null) builder.setSmallIcon(icon) else builder.setSmallIcon(R.drawable.netcare_meter)
        val quality = if (bangla) {
            "পিং ${pingText(latency.ping())} · লস ${lossText(latency.loss())}"
        } else {
            "Ping ${pingText(latency.ping())} · Loss ${lossText(latency.loss())}"
        }
        val line = if (online) "$quality · $todayLabel $total" else "$status · $todayLabel $total"
        val more = if (online) "$status\n$line\n$detail" else "$line\n$detail"
        builder
            .setContentTitle("↓ ${bytes(down)}/s   ↑ ${bytes(up)}/s")
            .setContentText(line)
            .setSubText(status)
            .setStyle(Notification.BigTextStyle().bigText(more))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, R.drawable.netcare_meter),
                    if (bangla) "বন্ধ করুন" else "Turn off",
                    stop,
                ).build(),
            )
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }
}

/** Brings the meter back after a restart or an app update, if it was on. */
class LiveMeterBoot : BroadcastReceiver() {
    private val starts = setOf(
        Intent.ACTION_BOOT_COMPLETED,
        // Some phones send this instead after a fast restart.
        "android.intent.action.QUICKBOOT_POWERON",
        Intent.ACTION_MY_PACKAGE_REPLACED,
    )

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action !in starts) return
        if (LiveUsageStore.get(context).enabled) runCatching { LiveMeterService.start(context) }
    }
}
