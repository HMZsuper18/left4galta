package com.left4galta.game

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.InterfaceAddress
import java.net.NetworkInterface
import java.util.concurrent.atomic.AtomicBoolean

class LanPlugin(private val activity: Activity) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        private const val METHOD_CHANNEL = "com.left4galta/lan"
        private const val EVENT_CHANNEL = "com.left4galta/lan_discovery"
        private const val DISCOVERY_PORT = 4242
        private const val DISCOVERY_QUERY = "L4G_DISCOVER_V1"
        private const val REQUEST_LOCAL_NETWORK = 8801
        private const val LOCAL_NETWORK_PERMISSION = "android.permission.ACCESS_LOCAL_NETWORK"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var advertiser: Advertiser? = null
    private var browser: Browser? = null
    private val multicastLock = MulticastLock(activity)
    private var pendingPermissionResult: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(this) }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }
    }

    fun dispose() {
        stopAdvertising()
        stopDiscovery()
        eventChannel?.setStreamHandler(null)
        methodChannel?.setMethodCallHandler(null)
        pendingPermissionResult = null
        multicastLock.release()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "localIp" -> result.success(LanAddress.wifiIpv4(activity))
            "bindWifi" -> result.success(WifiBinding.bindToWifi(activity) != null)
            "unbindWifi" -> {
                WifiBinding.unbind(activity)
                result.success(true)
            }
            "startAdvertising" -> {
                val code = call.argument<String>("code") ?: ""
                val port = call.argument<Int>("port") ?: 4243
                val name = call.argument<String>("name") ?: "Left 4 Galta"
                startAdvertising(code, port, name)
                result.success(true)
            }
            "stopAdvertising" -> {
                stopAdvertising()
                result.success(true)
            }
            "startDiscovery" -> {
                startDiscovery()
                result.success(true)
            }
            "stopDiscovery" -> {
                stopDiscovery()
                result.success(true)
            }
            "hasLocalNetworkPermission" -> result.success(hasLocalNetworkPermission())
            "requestLocalNetworkPermission" -> requestLocalNetworkPermission(result)
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun hasLocalNetworkPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 37) return true
        return activity.checkSelfPermission(LOCAL_NETWORK_PERMISSION) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestLocalNetworkPermission(result: MethodChannel.Result) {
        if (hasLocalNetworkPermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("busy", "Another permission request is in progress", null)
            return
        }
        pendingPermissionResult = result
        activity.requestPermissions(arrayOf(LOCAL_NETWORK_PERMISSION), REQUEST_LOCAL_NETWORK)
    }

    fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode != REQUEST_LOCAL_NETWORK) return
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    private fun startAdvertising(code: String, port: Int, name: String) {
        stopAdvertising()
        WifiBinding.bindToWifi(activity)
        multicastLock.acquire()
        advertiser = Advertiser(code, port, name) { room ->
            mainHandler.post { eventSink?.success(room) }
        }.also { it.start() }
    }

    private fun stopAdvertising() {
        advertiser?.close()
        advertiser = null
        if (browser == null) {
            multicastLock.release()
            WifiBinding.unbind(activity)
        }
    }

    private fun startDiscovery() {
        if (browser != null) return
        WifiBinding.bindToWifi(activity)
        multicastLock.acquire()
        browser = Browser { room ->
            mainHandler.post { eventSink?.success(room) }
        }.also { it.start() }
    }

    private fun stopDiscovery() {
        browser?.close()
        browser = null
        if (advertiser == null) {
            multicastLock.release()
            WifiBinding.unbind(activity)
        }
    }

    private inner class Advertiser(
        private val code: String,
        private val port: Int,
        private val name: String,
        private val onRoom: (Map<String, Any?>) -> Unit,
    ) : AutoCloseable {
        private val running = AtomicBoolean(false)
        private var socket: DatagramSocket? = null
        private var thread: Thread? = null

        fun start() {
            if (!running.compareAndSet(false, true)) return
            thread = Thread {
                runCatching {
                    val datagram = DatagramSocket(null).apply {
                        reuseAddress = true
                        broadcast = true
                        bind(InetSocketAddress(DISCOVERY_PORT))
                    }
                    socket = datagram
                    val buffer = ByteArray(512)
                    while (running.get()) {
                        val packet = DatagramPacket(buffer, buffer.size)
                        try {
                            datagram.receive(packet)
                        } catch (_: Exception) {
                            continue
                        }
                        val text = String(packet.data, 0, packet.length)
                        if (text != DISCOVERY_QUERY) continue
                        val reply = JSONObject()
                            .put("v", 1)
                            .put("name", name)
                            .put("code", code)
                            .put("port", port)
                            .toString()
                            .toByteArray()
                        runCatching {
                            datagram.send(DatagramPacket(reply, reply.size, packet.address, packet.port))
                        }
                    }
                }
            }.apply {
                name = "l4g-discovery-advertiser"
                isDaemon = true
                start()
            }
        }

        override fun close() {
            running.set(false)
            runCatching { socket?.close() }
            socket = null
            thread?.interrupt()
            thread = null
        }
    }

    private inner class Browser(
        private val onRoom: (Map<String, Any?>) -> Unit,
    ) : AutoCloseable {
        private val running = AtomicBoolean(false)
        private var socket: DatagramSocket? = null
        private var thread: Thread? = null
        private val seen = mutableMapOf<String, Long>()

        fun start() {
            if (!running.compareAndSet(false, true)) return
            thread = Thread {
                runCatching {
                    val datagram = DatagramSocket(null).apply {
                        reuseAddress = true
                        broadcast = true
                        bind(InetSocketAddress(0))
                        soTimeout = 350
                    }
                    socket = datagram
                    val buffer = ByteArray(2048)
                    while (running.get()) {
                        val query = DISCOVERY_QUERY.toByteArray()
                        LanAddress.broadcastAddresses().forEach { address ->
                            runCatching {
                                datagram.send(DatagramPacket(query, query.size, InetAddress.getByName(address), DISCOVERY_PORT))
                            }
                        }
                        val deadline = System.currentTimeMillis() + 850
                        while (running.get() && System.currentTimeMillis() < deadline) {
                            val packet = DatagramPacket(buffer, buffer.size)
                            try {
                                datagram.receive(packet)
                            } catch (_: Exception) {
                                continue
                            }
                            val text = String(packet.data, 0, packet.length)
                            val json = runCatching { JSONObject(text) }.getOrNull() ?: continue
                            if (json.optInt("v", 0) != 1) continue
                            val host = packet.address?.hostAddress ?: continue
                            val code = json.optString("code")
                            if (code.isBlank()) continue
                            val key = "$host:${json.optInt("port")}:$code"
                            val now = System.currentTimeMillis()
                            val last = seen[key] ?: 0L
                            if (now - last < 1200) continue
                            seen[key] = now
                            onRoom(
                                mapOf(
                                    "name" to json.optString("name", "Left 4 Galta"),
                                    "host" to host,
                                    "port" to json.optInt("port", 4243),
                                    "code" to code,
                                ),
                            )
                        }
                    }
                }
            }.apply {
                name = "l4g-discovery-browser"
                isDaemon = true
                start()
            }
        }

        override fun close() {
            running.set(false)
            runCatching { socket?.close() }
            socket = null
            thread?.interrupt()
            thread = null
        }
    }
}

private object LanAddress {
    fun wifiIpv4(context: Context): String? {
        runCatching {
            NetworkInterface.getNetworkInterfaces().asSequence()
                .filter { it.isUp && !it.isLoopback }
                .filter {
                    val name = it.name.lowercase()
                    name.startsWith("wlan") || name.startsWith("ap") ||
                        name.startsWith("swlan") || name.startsWith("eth")
                }
                .flatMap { it.inetAddresses.asSequence() }
                .filterIsInstance<Inet4Address>()
                .firstOrNull { it.isLanAddress() }
                ?.hostAddress
        }.getOrNull()?.let { return it }

        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm != null) {
            val wifi = cm.allNetworks.firstOrNull { network ->
                cm.getNetworkCapabilities(network)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
            }
            if (wifi != null) {
                val address = cm.getLinkProperties(wifi)?.linkAddresses
                    ?.mapNotNull { it.address as? Inet4Address }
                    ?.firstOrNull { it.isLanAddress() }
                if (address != null) return address.hostAddress
            }
        }
        return null
    }

    private fun Inet4Address.isLanAddress(): Boolean {
        if (isLoopbackAddress || isLinkLocalAddress) return false
        val bytes = address
        val cgnat = (bytes[0].toInt() and 0xff) == 100 && (bytes[1].toInt() and 0xff) in 64..127
        return !cgnat
    }

    fun broadcastAddresses(): Set<String> {
        val out = linkedSetOf("255.255.255.255")
        runCatching {
            NetworkInterface.getNetworkInterfaces().asSequence()
                .filter { it.isUp && !it.isLoopback }
                .flatMap { it.interfaceAddresses.asSequence() }
                .mapNotNull { it as InterfaceAddress }
                .mapNotNull { it.broadcast }
                .forEach { out.add(it.hostAddress ?: return@forEach) }
        }
        return out
    }
}

private object WifiBinding {
    fun bindToWifi(context: Context): Network? {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return null
        val wifi = cm.allNetworks.firstOrNull { network ->
            cm.getNetworkCapabilities(network)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: return null
        return if (cm.bindProcessToNetwork(wifi)) wifi else null
    }

    fun unbind(context: Context) {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        cm?.bindProcessToNetwork(null)
    }
}

private class MulticastLock(context: Context) {
    private val wifiManager = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private var lock: WifiManager.MulticastLock? = null

    fun acquire() {
        if (lock?.isHeld == true) return
        lock = wifiManager.createMulticastLock("left4galta-lan").apply {
            setReferenceCounted(false)
            runCatching { acquire() }
        }
    }

    fun release() {
        lock?.let { runCatching { if (it.isHeld) it.release() } }
        lock = null
    }
}
