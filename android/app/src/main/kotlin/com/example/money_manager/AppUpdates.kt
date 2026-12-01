package com.example.money_manager

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.security.Signature
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

internal class AppUpdates(private val activity: MainActivity) {
    private val packageManager = activity.packageManager
    private val productionPackage = "com.example.money_manager"
    private val apkType = "application/vnd.android.package-archive"
    private val signingFlag: Int
        get() = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
            else PackageManager.GET_SIGNATURES
    private val enabled: Boolean
        get() = activity.packageName == productionPackage &&
            activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "com.example.money_manager/app_updates")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("installed", "verifyMetadata", "verifyApk", "installApk")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                CoroutineScope(Dispatchers.IO).launch {
                    try {
                        val installed = packageManager.getPackageInfo(activity.packageName, signingFlag)
                        val immutableResult = when (call.method) {
                            "installed" -> mapOf(
                                "version" to (installed.versionName ?: "—"),
                                "code" to code(installed),
                                "sdk" to Build.VERSION.SDK_INT,
                                "certificate" to signer(installed)?.let { digest(it) },
                                "production" to (enabled && signer(installed) != null)
                            )
                            "verifyMetadata" -> verifyMetadata(call, installed)
                            else -> verifyApk(call, installed)
                        }
                        launch(Dispatchers.Main) {
                            try {
                                if (call.method == "installApk") {
                                    result.success(openInstaller(immutableResult as File))
                                } else {
                                    result.success(if (call.method == "verifyApk") null else immutableResult)
                                }
                            } catch (_: Exception) {
                                result.error("UPDATE_INSTALLER", "Could not open the Android installer.", null)
                            }
                        }
                    } catch (problem: UpdateRejected) {
                        launch(Dispatchers.Main) { result.error("UPDATE_REJECTED", problem.message, null) }
                    } catch (_: Exception) {
                        launch(Dispatchers.Main) { result.error("UPDATE_ERROR", "Android could not verify the update.", null) }
                    }
                }
            }
    }

    private fun verifyMetadata(call: MethodCall, installed: PackageInfo): Boolean {
        if (!enabled) return false
        val signer = signer(installed) ?: return false
        val payload = call.argument<ByteArray>("metadata") ?: return false
        val signature = call.argument<ByteArray>("signature") ?: return false
        if (payload.size > 65536 || signature.size > 4096) return false
        val cert = CertificateFactory.getInstance("X.509")
            .generateCertificate(signer.inputStream()) as X509Certificate
        val key = cert.publicKey
        val algorithm = when (key.algorithm) {
            "RSA" -> "SHA256withRSA"
            "EC" -> "SHA256withECDSA"
            else -> return false
        }
        return Signature.getInstance(algorithm).run {
            initVerify(key)
            update(payload)
            verify(signature)
        }
    }

    private fun verifyApk(call: MethodCall, installed: PackageInfo): File {
        if (!enabled) throw UpdateRejected("Updates are enabled only for the production app.")
        val path = call.argument<String>("path") ?: throw UpdateRejected("Missing update file.")
        val file = File(path).canonicalFile
        val folder = file.parentFile ?: throw UpdateRejected("Invalid update file.")
        val updatesRoot = File(activity.cacheDir, "money_manager_updates").canonicalFile
        if (folder.parentFile != updatesRoot || !folder.name.startsWith("mm_update_") ||
            file.name != "update.apk" || !file.isFile) {
            throw UpdateRejected("The APK is outside the app’s private update directory.")
        }
        val size = number(call, "size")
        val expected = call.argument<String>("checksum")
        if (size !in 1L..536870912L || file.length() != size ||
            expected == null || !Regex("[a-f0-9]{64}").matches(expected)) {
            throw UpdateRejected("The APK does not match its signed file size or checksum.")
        }
        val sha = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                sha.update(buffer, 0, read)
            }
        }
        if (hex(sha.digest()) != expected) throw UpdateRejected("APK checksum verification failed.")
        val archive = packageManager.getPackageArchiveInfo(file.path, signingFlag)
            ?: throw UpdateRejected("Android could not read the APK.")
        val minimumSdk = archive.applicationInfo?.minSdkVersion?.toLong()
        if (minimumSdk == null || minimumSdk != number(call, "minSdk") ||
            minimumSdk > Build.VERSION.SDK_INT) {
            throw UpdateRejected("The APK requires a different Android version.")
        }
        val version = number(call, "code")
        if (archive.packageName != productionPackage) throw UpdateRejected("The APK has the wrong package ID.")
        if (code(archive) != version || code(archive) <= code(installed) ||
            archive.versionName != call.argument<String>("version")) {
            throw UpdateRejected("The APK version differs from the signed update or is not newer.")
        }
        val currentSigner = signer(installed)
        val archiveSigner = signer(archive)
        if (currentSigner == null || archiveSigner == null ||
            !MessageDigest.isEqual(archiveSigner, currentSigner)) {
            throw UpdateRejected("The APK signing certificate is incompatible. Keep the installed app and data.")
        }
        return file
    }

    private fun openInstaller(file: File): String {
        if (!packageManager.canRequestPackageInstalls()) {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}")))
            return "permission"
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.update_files", file)
        activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, apkType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return "installer"
    }

    private fun number(call: MethodCall, argument: String): Long =
        call.argument<Number>(argument)?.toLong() ?: -1

    @Suppress("DEPRECATION")
    private fun code(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signer(info: PackageInfo): ByteArray? =
        (if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners
        else info.signatures)?.singleOrNull()?.toByteArray()

    private fun digest(bytes: ByteArray) = hex(MessageDigest.getInstance("SHA-256").digest(bytes))
    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }

    private class UpdateRejected(message: String) : Exception(message)
}
