package com.avukat.avukat_takip

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// UETS SMS bildirimlerini okumak için küçük bir köprü.
class MainActivity : FlutterFragmentActivity() {
    private val kanal = "avukat_ajanda/sms"
    private val izinKodu = 4711
    private var bekleyenIzin: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "avukat_ajanda/widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "guncelle") {
                    AjandaWidget.hepsiniGuncelle(this)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, kanal)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "izinVarMi" -> result.success(izinVar())
                    "izinIste" -> {
                        if (izinVar()) {
                            result.success(true)
                        } else {
                            bekleyenIzin?.success(false)
                            bekleyenIzin = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_SMS),
                                izinKodu,
                            )
                        }
                    }
                    "oku" -> {
                        if (!izinVar()) {
                            result.error("izin", "SMS okuma izni yok", null)
                        } else {
                            val sonra = (call.argument<Number>("sonra") ?: 0).toLong()
                            try {
                                result.success(oku(sonra))
                            } catch (e: Exception) {
                                result.error("okuma", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun izinVar(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED

    private fun oku(sonra: Long): List<Map<String, Any?>> {
        val liste = mutableListOf<Map<String, Any?>>()
        val imlec = contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("_id", "address", "body", "date"),
            "date > ?",
            arrayOf(sonra.toString()),
            "date DESC",
        ) ?: return liste
        imlec.use {
            var say = 0
            while (it.moveToNext() && say < 300) {
                liste.add(
                    mapOf(
                        "id" to it.getLong(0).toString(),
                        "gonderen" to it.getString(1),
                        "metin" to it.getString(2),
                        "tarih" to it.getLong(3),
                    ),
                )
                say++
            }
        }
        return liste
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == izinKodu) {
            bekleyenIzin?.success(
                grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED,
            )
            bekleyenIzin = null
        }
    }
}
