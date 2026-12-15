package com.ridepilot.ridepilot

import android.Manifest
import android.bluetooth.*
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val batteryService = UUID.fromString("0000180f-0000-1000-8000-00805f9b34fb")
    private val batteryLevel = UUID.fromString("00002a19-0000-1000-8000-00805f9b34fb")
    private val ancsService = UUID.fromString("7905f431-b5ce-4e99-a40f-4b1e122d00d0")
    private val ancsSource = UUID.fromString("9fbf120d-6301-42d9-8c58-25e699a21dbd")
    private val cccd = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    private var sink: EventChannel.EventSink? = null
    private var gatt: BluetoothGatt? = null
    private var ready = false
    private var pendingBatteryRead = false
    private var scanning = false
    private var scanCallback: ScanCallback? = null
    private val bt get() = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
    private fun emit(type: String, value: Any) = handler.post { sink?.success(mapOf("type" to type, "value" to value)) }
    private fun allowed(): Boolean = ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
    private fun requestPermission() { ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.ACCESS_FINE_LOCATION), 103) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "ridepilot/ble_events").setStreamHandler(object: EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ridepilot/ble").setMethodCallHandler { call, result ->
            when(call.method) {
                "scan" -> { if (!allowed()) { requestPermission(); result.error("PERMISSION", "Grant Location permission and retry", null) } else { scan(); result.success(null) } }
                "disconnect" -> { stopScan(); gatt?.disconnect(); result.success(null) }
                "readBattery" -> { if (!ready) { pendingBatteryRead = true; emit("state", "Waiting for Bluetooth services before battery read"); result.success(null) } else { readBatteryNow(); result.success(null) } }
                else -> result.notImplemented()
            }
        }
    }
    private fun scan() {
        stopScan()
        if(!bt.isEnabled) { emit("error", "Enable Bluetooth first"); return }
        val scanner = bt.bluetoothLeScanner ?: run { emit("error", "BLE scanner unavailable"); return }
        emit("state", "Scanning for paired iPhone (15 seconds)")
        scanCallback = object: ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val device = result.device
                @Suppress("DEPRECATION") val bonded = device.bondState == BluetoothDevice.BOND_BONDED
                if(bonded && device.name?.isNotBlank() == true) {
                    stopScan()
                    emit("state", "Connecting to paired ${device.name}")
                    ready = false
                    gatt?.close()
                    gatt = device.connectGatt(this@MainActivity, false, callback, BluetoothDevice.TRANSPORT_LE)
                }
            }
            override fun onScanFailed(errorCode: Int) { scanning = false; emit("error", "BLE scan failed: $errorCode") }
        }
        scanning = true
        scanner.startScan(scanCallback)
        handler.postDelayed({ if(scanning) { stopScan(); emit("state", "No paired BLE device found") } },15000)
    }
    private fun stopScan() { if(scanning && allowed()) { try { bt.bluetoothLeScanner?.stopScan(scanCallback) } catch(_:Exception) {} }; scanning = false; scanCallback = null }
    private val callback = object: BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
            if(status == BluetoothGatt.GATT_SUCCESS && newState == BluetoothProfile.STATE_CONNECTED) { emit("state", "Connected; discovering services"); g.discoverServices() }
            else { ready = false; emit("state", "Disconnected (status $status)"); g.close(); if(gatt === g) gatt = null }
        }
        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
            if(status != BluetoothGatt.GATT_SUCCESS) { emit("error", "Service discovery failed: $status"); return }
            ready = true
            val hasBattery = g.getService(batteryService)?.getCharacteristic(batteryLevel) != null
            emit("state", "Services ready | Battery: ${if(hasBattery) "found" else "missing"} | ANCS: ${if(g.getService(ancsService)!=null) "found" else "missing"}")
            val source = g.getService(ancsService)?.getCharacteristic(ancsSource)
            if(source != null) {
                g.setCharacteristicNotification(source, true)
                val descriptor = source.getDescriptor(cccd)
                if(descriptor != null) { descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE; g.writeDescriptor(descriptor) }
            }
            if (pendingBatteryRead && source == null) { pendingBatteryRead = false; readBatteryNow() }
        }
        override fun onDescriptorWrite(g: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
            emit("state", "ANCS subscription ${if(status == BluetoothGatt.GATT_SUCCESS) "ready" else "failed ($status)"}")
            if(pendingBatteryRead) { pendingBatteryRead = false; readBatteryNow() }
        }
        @Suppress("DEPRECATION") override fun onCharacteristicRead(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
            if(status == BluetoothGatt.GATT_SUCCESS && characteristic.uuid == batteryLevel) emit("battery", characteristic.value?.firstOrNull()?.toInt()?.and(255) ?: -1)
            else emit("error", "GATT read status $status")
        }
        @Suppress("DEPRECATION") override fun onCharacteristicChanged(g: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            val bytes = characteristic.value ?: return
            if(characteristic.uuid == ancsSource && bytes.size >= 8) {
                val uid = (4..7).fold(0L) { acc, i -> acc or ((bytes[i].toLong() and 255) shl ((i-4)*8)) }
                emit("ancs", "event=${bytes[0].toInt() and 255}, category=${bytes[2].toInt() and 255}, uid=$uid")
            } else if(characteristic.uuid == batteryLevel && bytes.isNotEmpty()) emit("battery", bytes[0].toInt() and 255)
        }
    }
    private fun readBatteryNow() {
        val characteristic = gatt?.getService(batteryService)?.getCharacteristic(batteryLevel)
        if(characteristic == null) { emit("error", "Battery service unavailable after discovery; check selected device and pairing"); return }
        if(!allowed()) { emit("error", "Bluetooth/location permission missing"); return }
        if(gatt?.readCharacteristic(characteristic) != true) emit("error", "Battery read could not be started")
    }
    override fun onDestroy() { stopScan(); gatt?.close(); super.onDestroy() }
}
