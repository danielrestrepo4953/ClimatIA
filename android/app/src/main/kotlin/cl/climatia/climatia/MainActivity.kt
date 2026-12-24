package cl.climatia.climatia

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "climatia/demo").setMethodCallHandler { call, result ->
            if (call.method != "notify") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 41)
                result.error("permission", "Reintenta al aceptar", null)
            } else {
                val manager = getSystemService(NotificationManager::class.java)
                if (Build.VERSION.SDK_INT >= 26) {
                    manager.createNotificationChannel(NotificationChannel("demo", "Pruebas", NotificationManager.IMPORTANCE_DEFAULT))
                }
                manager.notify(1, NotificationCompat.Builder(this, "demo")
                    .setSmallIcon(android.R.drawable.ic_menu_compass)
                    .setContentTitle("ClimatIA · Demostración")
                    .setContentText(call.arguments.toString()).setAutoCancel(true).build())
                result.success(null)
            }
        }
    }
}
