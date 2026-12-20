package app.toneconquest

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import com.rmsl.juce.Java
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Flutter/native boundary for the audio engine and offline preset storage.
 *
 * The audio callback only receives atomic parameter/bypass commands through
 * tc_api.h. Preset document I/O runs on the Android UI thread and never on the
 * audio callback.
 */
class MainActivity : FlutterActivity() {
    private var pendingStart: MethodChannel.Result? = null
    private var pendingDocumentResult: MethodChannel.Result? = null
    private var pendingExportJson: String? = null
    private var pendingDocumentImport = false

    override fun onCreate(savedInstanceState: Bundle?) {
        Java.initialiseJUCE(this)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "version" -> result.success(EngineNative.nativeVersion())
                        "apiVersion" -> result.success(EngineNative.nativeApiVersion())
                        "juceVersion" -> result.success(EngineNative.nativeJuceVersion())
                        "start" -> startWithPermission(result)
                        "stop" -> result.success(EngineNative.nativeStop() == 0)
                        "isRunning" -> result.success(EngineNative.nativeIsRunning() == 1)
                        "audioDeviceName" -> result.success(EngineNative.nativeAudioDeviceName())
                        "audioSampleRate" -> result.success(EngineNative.nativeAudioSampleRate())
                        "inputChannels" -> result.success(EngineNative.nativeInputChannels())
                        "inputChannel" -> result.success(EngineNative.nativeInputChannel())
                        "setInputChannel" -> {
                            val channel = call.argument<Int>("channel") ?: -1
                            result.success(EngineNative.nativeSetInputChannel(channel) == 0)
                        }
                        "setBypass" -> {
                            val block = call.argument<Int>("block") ?: -1
                            val bypassed = call.argument<Boolean>("bypassed") ?: false
                            result.success(EngineNative.nativeSetBypass(block, bypassed) == 0)
                        }
                        "setParameter" -> {
                            val parameter = call.argument<Int>("parameter") ?: -1
                            val value = call.argument<Double>("value")?.toFloat() ?: Float.NaN
                            result.success(EngineNative.nativeSetParameter(parameter, value) == 0)
                        }
                        "setChainOrder" -> {
                            val blocks = call.argument<List<Int>>("blocks") ?: emptyList()
                            result.success(EngineNative.nativeSetChainOrder(blocks.toIntArray()) == 0)
                        }
                        "setGridRouting" -> {
                            val slots = call.argument<List<Int>>("slots") ?: emptyList()
                            val outputs = call.argument<List<Int>>("outputs") ?: emptyList()
                            val rows = call.argument<Int>("rows") ?: 0
                            val columns = call.argument<Int>("columns") ?: 0
                            result.success(
                                EngineNative.nativeSetGridRouting(
                                    slots.toIntArray(),
                                    outputs.toIntArray(),
                                    rows,
                                    columns,
                                ) == 0
                            )
                        }
                        "setGridMixer" -> {
                            val levels = (call.argument<List<Double>>("levels") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val pans = (call.argument<List<Double>>("pans") ?: emptyList())
                                .map { it.toFloat() }.toFloatArray()
                            val separateB = (call.argument<List<Boolean>>("separateB") ?: emptyList())
                                .map { if (it) 1 else 0 }.toIntArray()
                            val pairs = call.argument<Int>("pairs") ?: 0
                            result.success(
                                EngineNative.nativeSetGridMixer(
                                    levels,
                                    pans,
                                    separateB,
                                    pairs,
                                ) == 0
                            )
                        }
                        "takePeakLevel" -> result.success(EngineNative.nativeTakePeakLevel().toDouble())
                        "takeStudioGainReductionDb" -> result.success(EngineNative.nativeTakeStudioGainReductionDb().toDouble())
                        "takeOpticalGainReductionDb" -> result.success(EngineNative.nativeTakeOpticalGainReductionDb().toDouble())
                        "takeVintageGainReductionDb" -> result.success(EngineNative.nativeTakeVintageGainReductionDb().toDouble())
                        "takeVcaGainReductionDb" -> result.success(EngineNative.nativeTakeVcaGainReductionDb().toDouble())
                        "takeTubeGainReductionDb" -> result.success(EngineNative.nativeTakeTubeGainReductionDb().toDouble())
                        "takeDigitalGainReductionDb" -> result.success(EngineNative.nativeTakeDigitalGainReductionDb().toDouble())
                        "gateGainReductionDb" -> result.success(EngineNative.nativeGateGainReductionDb().toDouble())

                        "listPresets" -> result.success(listPresets())
                        "loadPreset" -> result.success(readPreset(requirePresetId(call.argument<String>("id"))))
                        "savePreset" -> {
                            val id = call.argument<String>("id") ?: UUID.randomUUID().toString()
                            val name = call.argument<String>("name")?.trim().orEmpty()
                            val json = call.argument<String>("json").orEmpty()
                            result.success(savePreset(id, name, json))
                        }
                        "renamePreset" -> {
                            val id = requirePresetId(call.argument<String>("id"))
                            val name = call.argument<String>("name")?.trim().orEmpty()
                            result.success(renamePreset(id, name))
                        }
                        "deletePreset" -> result.success(deletePreset(requirePresetId(call.argument<String>("id"))))
                        "importPreset" -> launchPresetImport(result)
                        "exportPreset" -> {
                            val json = call.argument<String>("json").orEmpty()
                            JSONObject(json)
                            val filename = safeExportName(call.argument<String>("filename"))
                            launchPresetExport(filename, json, result)
                        }
                        "sharePreset" -> {
                            val json = call.argument<String>("json").orEmpty()
                            JSONObject(json)
                            sharePreset(json, call.argument<String>("name") ?: "Tone Conquest preset")
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Throwable) {
                    result.error("tone_conquest_error", error.message ?: "Operation failed", null)
                }
            }
    }

    private fun startWithPermission(result: MethodChannel.Result) {
        val granted = checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

        if (granted) {
            result.success(EngineNative.nativeStart() == 0)
            return
        }

        pendingStart = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_RECORD_AUDIO)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_RECORD_AUDIO) return

        val result = pendingStart ?: return
        pendingStart = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val started = if (granted) EngineNative.nativeStart() else EngineNative.nativeStartOutputOnly()
        result.success(started == 0)
    }

    // ---------------------------------------------------------------------
    // Local preset repository. Files stay in the app-private sandbox.
    // ---------------------------------------------------------------------

    private fun presetsDirectory(): File {
        return File(filesDir, "presets").apply { if (!exists()) mkdirs() }
    }

    private fun requirePresetId(value: String?): String {
        val id = value?.trim().orEmpty()
        require(ID_PATTERN.matches(id)) { "Invalid preset identifier" }
        return id
    }

    private fun presetFile(id: String): File = File(presetsDirectory(), "$id.json")

    private fun listPresets(): List<Map<String, Any>> {
        return presetsDirectory().listFiles()
            ?.filter { it.isFile && it.extension.equals("json", ignoreCase = true) }
            ?.mapNotNull { file ->
                runCatching {
                    val json = JSONObject(file.readText(Charsets.UTF_8))
                    mapOf(
                        "id" to file.nameWithoutExtension,
                        "name" to json.optString("name", file.nameWithoutExtension),
                        "updatedAt" to file.lastModified(),
                    )
                }.getOrNull()
            }
            ?.sortedBy { (it["name"] as? String).orEmpty().lowercase() }
            ?: emptyList()
    }

    private fun readPreset(id: String): String {
        val file = presetFile(id)
        require(file.isFile) { "Preset not found" }
        return file.readText(Charsets.UTF_8).also { JSONObject(it) }
    }

    private fun savePreset(id: String, name: String, jsonText: String): Boolean {
        require(ID_PATTERN.matches(id)) { "Invalid preset identifier" }
        require(name.isNotBlank() && name.length <= 80) { "Preset name must be 1–80 characters" }
        val json = JSONObject(jsonText)
        json.put("name", name)
        if (!json.has("schemaVersion")) json.put("schemaVersion", 1)
        json.put("updatedAt", System.currentTimeMillis())
        writePresetFile(presetFile(id), json.toString())
        return true
    }

    private fun renamePreset(id: String, name: String): Boolean {
        require(name.isNotBlank() && name.length <= 80) { "Preset name must be 1–80 characters" }
        val json = JSONObject(readPreset(id))
        json.put("name", name)
        json.put("updatedAt", System.currentTimeMillis())
        writePresetFile(presetFile(id), json.toString())
        return true
    }

    private fun deletePreset(id: String): Boolean {
        val file = presetFile(id)
        require(file.isFile) { "Preset not found" }
        return file.delete()
    }

    private fun writePresetFile(file: File, content: String) {
        val temporary = File(file.parentFile, file.name + ".tmp")
        temporary.writeText(content, Charsets.UTF_8)
        if (!temporary.renameTo(file)) {
            file.writeText(content, Charsets.UTF_8)
            temporary.delete()
        }
    }

    // ---------------------------------------------------------------------
    // Android Storage Access Framework for portable preset JSON files.
    // ---------------------------------------------------------------------

    private fun launchPresetImport(result: MethodChannel.Result) {
        require(pendingDocumentResult == null) { "A document operation is already open" }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        pendingDocumentResult = result
        pendingDocumentImport = true
        startActivityForResult(intent, REQUEST_IMPORT_PRESET)
    }

    private fun launchPresetExport(filename: String, json: String, result: MethodChannel.Result) {
        require(pendingDocumentResult == null) { "A document operation is already open" }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, filename)
        }
        pendingExportJson = json
        pendingDocumentResult = result
        pendingDocumentImport = false
        startActivityForResult(intent, REQUEST_EXPORT_PRESET)
    }

    @Deprecated("Handled for Android document picker callbacks")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_IMPORT_PRESET && requestCode != REQUEST_EXPORT_PRESET) return

        val result = pendingDocumentResult ?: return
        pendingDocumentResult = null
        val uri: Uri? = data?.data

        try {
            if (resultCode != Activity.RESULT_OK || uri == null) {
                result.success(null)
                return
            }

            if (requestCode == REQUEST_IMPORT_PRESET) {
                val json = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
                    ?: throw IllegalStateException("Could not read the selected preset")
                JSONObject(json)
                result.success(json)
            } else {
                val json = pendingExportJson ?: throw IllegalStateException("No preset to export")
                contentResolver.openOutputStream(uri, "w")?.bufferedWriter(Charsets.UTF_8)?.use { it.write(json) }
                    ?: throw IllegalStateException("Could not write the selected destination")
                result.success(true)
            }
        } catch (error: Throwable) {
            result.error("preset_document_error", error.message ?: "Preset file operation failed", null)
        } finally {
            pendingExportJson = null
        }
    }

    private fun sharePreset(json: String, name: String) {
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "application/json"
            putExtra(Intent.EXTRA_SUBJECT, name)
            putExtra(Intent.EXTRA_TEXT, json)
        }
        startActivity(Intent.createChooser(intent, "Share preset"))
    }

    private fun safeExportName(value: String?): String {
        val clean = value?.trim().orEmpty()
            .replace(Regex("[^A-Za-z0-9._ -]"), "")
            .take(70)
            .ifBlank { "Tone-Conquest-preset" }
        return if (clean.endsWith(".json", ignoreCase = true)) clean else "$clean.json"
    }

    private companion object {
        const val CHANNEL = "app.toneconquest/engine"
        const val REQUEST_RECORD_AUDIO = 4001
        const val REQUEST_IMPORT_PRESET = 4002
        const val REQUEST_EXPORT_PRESET = 4003
        val ID_PATTERN = Regex("^[A-Za-z0-9_-]{1,80}$")
    }
}
