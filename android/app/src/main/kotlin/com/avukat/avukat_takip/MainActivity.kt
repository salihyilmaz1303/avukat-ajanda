package com.avukat.avukat_takip

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// UETS SMS bildirimlerini okumak için küçük bir köprü.
class MainActivity : FlutterFragmentActivity() {
    private val kanal = "avukat_ajanda/sms"
    private val izinKodu = 4711
    private var bekleyenIzin: MethodChannel.Result? = null
    private var bekleyenSecim: MethodChannel.Result? = null

    private val secici =
        registerForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { r ->
            try {
                secimBitti(
                    Identity.getAuthorizationClient(this)
                        .getAuthorizationResultFromIntent(r.data),
                )
            } catch (e: Exception) {
                bekleyenSecim?.error("google", e.message, null)
                bekleyenSecim = null
            }
        }

    private fun secimBitti(s: AuthorizationResult) {
        bekleyenSecim?.success(s.tokenResponseParams?.getString("picked_file_ids"))
        bekleyenSecim = null
    }

    /// Google'ın dosya seçim sayfası: yalnız ofisin paylaştığı dosyalar.
    private fun dosyaSec(dosyalar: String, sonuc: MethodChannel.Result) {
        bekleyenSecim?.error("google", "Yeni bir seçim başlatıldı", null)
        bekleyenSecim = sonuc
        val istek = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope("https://www.googleapis.com/auth/drive.file")))
            .setOptOutIncludingGrantedScopes(true)
            .setPrompt(
                AuthorizationRequest.Prompt.CONSENT or
                    AuthorizationRequest.Prompt.SELECT_ACCOUNT,
            )
            .addResourceParameter(
                AuthorizationRequest.ResourceParameter.PICKER_OAUTH_TRIGGER, "true",
            )
            .addResourceParameter(
                AuthorizationRequest.ResourceParameter.PICKER_ALLOW_MULTIPLE, "true",
            )
            .addResourceParameter(
                AuthorizationRequest.ResourceParameter.PICKER_FILE_IDS, dosyalar,
            )
            .build()
        Identity.getAuthorizationClient(this).authorize(istek)
            .addOnSuccessListener { s ->
                val bekleyen = s.pendingIntent
                if (s.hasResolution() && bekleyen != null) {
                    secici.launch(IntentSenderRequest.Builder(bekleyen.intentSender).build())
                } else {
                    secimBitti(s)
                }
            }
            .addOnFailureListener { e ->
                bekleyenSecim?.error("google", e.message, null)
                bekleyenSecim = null
            }
    }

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "avukat_ajanda/google")
            .setMethodCallHandler { call, result ->
                if (call.method == "dosyaSec") {
                    dosyaSec(call.argument<String>("dosyalar") ?: "", result)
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
