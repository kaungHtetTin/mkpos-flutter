package com.mkpos.mkpos_mobile

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.net.InetSocketAddress
import java.net.Socket
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

internal class PrintProfile(call: MethodCall) {
    val connection = call.argument<String>("connection") ?: "system"
    val paper = call.argument<String>("paper") ?: "80mm"
    val host = call.argument<String>("host") ?: ""
    val port = call.argument<Int>("port") ?: 9100
    val address = call.argument<String>("address") ?: ""
    val mode = call.argument<String>("bluetooth_mode") ?: "standard"
    val copies = call.argument<Int>("copies") ?: 1
    val cut = call.argument<Boolean>("cut") ?: false
    val color = call.argument<Boolean>("color") ?: true
    val landscape = paper == "a4" && call.argument<Boolean>("landscape") == true
    val documentPaper = paper == "a4" || paper == "a5"
    val dots = when {
        documentPaper -> 1000
        paper in listOf("50mm", "58mm") -> 384
        else -> 576
    }
    val width = when (paper) {
        "a4" -> if (landscape) 297 else 210
        "a5" -> 148
        else -> paper.removeSuffix("mm").toIntOrNull() ?: 0
    }
    val policy = ThermalTransfer.Policy.forConnection(connection, mode)

    init {
        require(connection in listOf("system", "bluetooth", "tcp"))
        require(paper in listOf("50mm", "58mm", "80mm", "85mm") || (documentPaper && connection == "system"))
        require(mode in listOf("standard", "compatibility"))
        require(copies in 1..10 && port in 1..65535)
        if (connection == "tcp") require(host.matches(Regex("[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}")))
        if (connection == "bluetooth") require(BluetoothAdapter.checkBluetoothAddress(address))
    }
}

@SuppressLint("MissingPermission") // permitted() gates both listing and RFCOMM operations.
internal class PrinterBridge(private val activity: Activity, messenger: BinaryMessenger) : Closeable {
    private val channel = MethodChannel(messenger, "mkpos/printer")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val watchdog = Executors.newSingleThreadScheduledExecutor()
    private val permissionCode = 3942
    private val spp = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private var pending: Pair<MethodCall, MethodChannel.Result>? = null
    private var active: MethodChannel.Result? = null
    private var view: ReceiptView? = null
    private var preview: ReceiptView? = null
    @Volatile private var socket: Closeable? = null
    @Volatile private var closed = false

    init { channel.setMethodCallHandler(::handle) }

    private fun permitted() = Build.VERSION.SDK_INT < 31 ||
        activity.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    fun permissionResult(code: Int): Boolean {
        if (code != permissionCode) return false
        val (call, result) = pending ?: return true
        pending = null
        if (permitted()) handle(call, result)
        else result.error("permission", "Allow Nearby devices to use a paired Bluetooth printer.", null)
        return true
    }

    private fun adapter(): BluetoothAdapter {
        val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter == null || !adapter.isEnabled) throw IllegalStateException("Enable Bluetooth and pair your printer in Android Settings.")
        return adapter
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            val method = call.method
            if (method == "pair") {
                activity.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                result.success(null)
                return
            }
            val config = PrintProfile(call)
            val needsBluetooth = method == "list" || (method in listOf("check","print","labels") && config.connection == "bluetooth")
            if (needsBluetooth && !permitted()) {
                if (pending != null) return result.error("busy", "Finish the Bluetooth permission request first.", null)
                pending = call to result
                activity.requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), permissionCode)
                return
            }
            if (method == "list") {
                val offset = (call.argument<Int>("offset") ?: 0).coerceAtLeast(0)
                val devices = adapter().bondedDevices.filter { it.type != BluetoothDevice.DEVICE_TYPE_LE }.sortedBy { it.address }
                val rows = devices.drop(offset).take(10).map { mapOf("address" to it.address, "name" to (it.name ?: "Paired device")) }
                result.success(mapOf("items" to rows, "total" to devices.size))
                return
            }
            if (method == "preview") {
                preview?.close()
                preview = ReceiptView(activity, config, true) { data, error ->
                    preview = null
                    if (error == null) result.success(data) else result.error("preview", error, null)
                }
                preview?.start(call)
                return
            }
            if (method !in listOf("check", "print", "labels")) return result.notImplemented()
            if (active != null) return result.error("busy", "Another print or connection check is active.", null)
            active = result
            if (method == "check") {
                if (config.connection == "system") finish("Select your printer in the Android print dialog.", null)
                else transfer(config, null)
                return
            }
            if (method == "labels") {
                require(config.connection != "system" && config.copies == 1)
                transfer(config, LabelJob(call, config.policy.bandRows))
                return
            }
            view = ReceiptView(activity, config, false) { data, error ->
                view = null
                if (data is List<*> && error == null && !closed) {
                    transfer(config, data.filterIsInstance<ByteArray>())
                } else finish(data, error)
            }
            view?.start(call)
        } catch (e: Exception) {
            if (pending?.second === result) pending = null
            val message = if (e is IllegalStateException) e.message else "Check the printer settings and device permissions."
            if (active === result) finish(null, message ?: "Printer unavailable.")
            else result.error("printer", message, null)
        }
    }

    private fun finish(data: Any?, error: String?) {
        val result = active ?: return
        active = null
        if (error != null) result.error("printer", error, null) else result.success(data)
    }

    private fun closeSocket() {
        try { socket?.close() } catch (_: Exception) { }
        socket = null
    }

    private fun transfer(config: PrintProfile, frames: Iterable<ByteArray>?) {
        worker.execute {
            val progress = ThermalTransfer.Progress(SystemClock::elapsedRealtime)
            val timeout = watchdog.scheduleAtFixedRate({
                if (progress.expireIfStalled()) closeSocket()
            }, 1, 1, TimeUnit.SECONDS)
            var error: String? = null
            try {
                val output = if (config.connection == "tcp") {
                    val tcp = Socket()
                    socket = tcp
                    val endpoint = InetSocketAddress(config.host, config.port)
                    progress.check()
                    tcp.connect(endpoint, 8000)
                    tcp.getOutputStream()
                } else {
                    val device = adapter().getRemoteDevice(config.address)
                    if (device.bondState != BluetoothDevice.BOND_BONDED) throw IllegalStateException("Pair the printer first.")
                    val bt = device.createRfcommSocketToServiceRecord(spp)
                    socket = bt
                    progress.check()
                    bt.connect()
                    bt.outputStream
                }
                progress.check()
                progress.touch()
                if (frames != null) ThermalTransfer.send(output, frames, config.copies, config.policy, progress) { Thread.sleep(it) }
                progress.check()
            } catch (e: Exception) {
                val cause = when {
                    progress.expireIfStalled() -> "Printer connection stalled for 30 seconds."
                    e is IllegalStateException -> e.message ?: "Printer unavailable."
                    else -> "Cannot connect. Check the printer address, pairing and printer settings."
                }
                error = cause + if (frames != null) " Output may be partial. Check the paper before retrying." else ""
            } finally {
                timeout.cancel(false)
                closeSocket()
            }
            main.post { finish(if (frames == null) "Connection available. Use Test print to verify output." else "sent", error) }
        }
    }

    override fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        pending?.second?.error("closed", "Printer closed.", null)
        pending = null
        preview?.close()
        view?.close()
        finish(null, "Printing interrupted. Check the printer before retrying.")
        worker.shutdownNow()
        closeSocket()
        watchdog.shutdownNow()
    }
}
