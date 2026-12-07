package br.com.contas.contas_simples

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

// local_auth (biometria) exige FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "br.com.contas.contas_simples/dispositivo",
        ).setMethodCallHandler { call, result ->
            if (call.method == "capacidadeMemoria") {
                val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                val memInfo = ActivityManager.MemoryInfo()
                am.getMemoryInfo(memInfo)
                val stat = StatFs(filesDir.path)
                result.success(
                    mapOf(
                        "totalRamBytes" to memInfo.totalMem,
                        "availRamBytes" to memInfo.availMem,
                        "freeStorageBytes" to stat.availableBytes,
                        "isLowRamDevice" to am.isLowRamDevice,
                        "is64Bit" to Build.SUPPORTED_64_BIT_ABIS.isNotEmpty(),
                    ),
                )
            } else if (call.method == "sha256Arquivo") {
                // Confere o modelo de IA baixado (~490 MB) fora da thread principal.
                val caminho = call.argument<String>("caminho")
                if (caminho == null) {
                    result.error("ARGUMENTO", "caminho ausente", null)
                    return@setMethodCallHandler
                }
                val principal = Handler(Looper.getMainLooper())
                Thread {
                    try {
                        val hash = sha256(File(caminho))
                        principal.post { result.success(hash) }
                    } catch (e: Exception) {
                        principal.post { result.error("SHA256", e.message, null) }
                    }
                }.start()
            } else if (call.method == "vozNoAparelho") {
                // Lançamento por voz só usa o reconhecedor local (Android 12+):
                // sem ele o app não ouve, para o áudio nunca sair do aparelho.
                result.success(
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                        SpeechRecognizer.isOnDeviceRecognitionAvailable(this),
                )
            } else if (call.method == "baixarPacoteVozPtBr") {
                // Pede ao Android o pacote de idioma pt-BR do reconhecedor local
                // (Android 13+). O download é feito e mostrado pelo próprio sistema.
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                    !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)
                ) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val reconhecedor = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, "pt-BR")
                }
                try {
                    reconhecedor.triggerModelDownload(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                } finally {
                    reconhecedor.destroy()
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun sha256(arquivo: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        arquivo.inputStream().use { entrada ->
            val buffer = ByteArray(1 shl 20)
            while (true) {
                val lidos = entrada.read(buffer)
                if (lidos < 0) break
                digest.update(buffer, 0, lidos)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
