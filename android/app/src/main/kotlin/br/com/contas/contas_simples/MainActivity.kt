package br.com.contas.contas_simples

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import android.os.StatFs
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
            } else {
                result.notImplemented()
            }
        }
    }
}
