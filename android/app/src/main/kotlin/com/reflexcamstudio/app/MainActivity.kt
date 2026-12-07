package com.reflexcamstudio.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingPhoto: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.reflexcamstudio.app/photo_download")
            .setMethodCallHandler { call, result ->
                if (call.method != "savePhoto") {
                    result.notImplemented()
                } else if (pendingResult != null) {
                    result.error("busy", "Ya hay una descarga en curso.", null)
                } else {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("invalid_photo", "La fotografía está vacía.", null)
                    } else {
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/jpeg"
                            putExtra(Intent.EXTRA_TITLE, "ReflexCam-${System.currentTimeMillis()}.jpg")
                        }
                        pendingPhoto = bytes
                        pendingResult = result
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, SAVE_PHOTO_REQUEST)
                        } catch (error: ActivityNotFoundException) {
                            pendingPhoto = null
                            pendingResult = null
                            result.error("unavailable", "No hay una aplicación para guardar archivos.", null)
                        } catch (error: SecurityException) {
                            pendingPhoto = null
                            pendingResult = null
                            result.error("unavailable", "No se puede abrir el selector de archivos.", null)
                        }
                    }
                }
            }
    }

    @Deprecated("Android activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_PHOTO_REQUEST) return
        val result = pendingResult ?: return
        val bytes = pendingPhoto
        pendingResult = null
        pendingPhoto = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(false)
            return
        }
        val uri = data?.data
        if (uri == null || bytes == null) {
            result.error("save_failed", "No se recibió el archivo de destino.", null)
            return
        }
        thread(name = "save-gallery-photo") {
            try {
                val output = contentResolver.openOutputStream(uri, "wt")
                    ?: throw IOException("No se pudo abrir el archivo de destino.")
                output.use { it.write(bytes) }
                Handler(Looper.getMainLooper()).post { result.success(true) }
            } catch (error: IOException) {
                Log.e("PhotoDownload", "Error al guardar la fotografía", error)
                Handler(Looper.getMainLooper()).post {
                    result.error("save_failed", "No se pudo escribir la fotografía.", null)
                }
            } catch (error: SecurityException) {
                Log.e("PhotoDownload", "Sin acceso al archivo de destino", error)
                Handler(Looper.getMainLooper()).post {
                    result.error("save_failed", "Sin acceso al archivo de destino.", null)
                }
            } catch (error: RuntimeException) {
                Log.e("PhotoDownload", "Error del proveedor de archivos", error)
                Handler(Looper.getMainLooper()).post {
                    result.error("save_failed", "No se pudo guardar la fotografía.", null)
                }
            }
        }
    }

    override fun onDestroy() {
        pendingResult?.error("interrupted", "La descarga fue interrumpida.", null)
        pendingResult = null
        pendingPhoto = null
        super.onDestroy()
    }

    companion object {
        private const val SAVE_PHOTO_REQUEST = 4821
    }
}
