package com.mkpos.mkpos_mobile

import android.app.Activity
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.io.Closeable

/** The device can report loss immediately. Only an authenticated API response
 * allows the POS to come online and replay saved invoices. */
internal class NetworkEvents(activity: Activity, messenger: BinaryMessenger) :
    EventChannel.StreamHandler, Closeable {
    private val manager = activity.getSystemService(ConnectivityManager::class.java)
    private val channel = EventChannel(messenger, "mkpos/connectivity")
    private val main = Handler(Looper.getMainLooper())
    private var callback: ConnectivityManager.NetworkCallback? = null

    init { channel.setStreamHandler(this) }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val service = manager ?: return
        val watch = object : ConnectivityManager.NetworkCallback() {
            private var previous: Boolean? = null
            fun update() {
                main.post {
                    if (this !== callback) return@post
                    val network = service.activeNetwork
                    val available = service.getNetworkCapabilities(network)
                        ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
                    if (previous != available) events.success(available)
                    previous = available
                }
            }
            override fun onLost(network: Network) = update()
            override fun onAvailable(network: Network) = update()
            override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) = update()
        }
        service.registerDefaultNetworkCallback(watch)
        callback = watch
        watch.update()
    }

    override fun onCancel(arguments: Any?) {
        callback?.let { manager?.unregisterNetworkCallback(it) }
        callback = null
    }

    override fun close() {
        onCancel(null)
        channel.setStreamHandler(null)
    }
}