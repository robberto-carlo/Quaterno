package dev.carlo.quaterno

import android.content.*
import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.IOException
import java.io.ByteArrayOutputStream
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.util.Size
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import java.util.concurrent.Executors

private const val UNCLASSIFIED = -1
/** Photos analysed per call, so results appear little by little. */
private const val SCAN_BATCH = 4
private const val CLASSIFICATION_SIZE = 512

/** Bridge between Flutter and Android: permissions, gallery, settings and PDF. */
class MainActivity : FlutterActivity() {
    private val queue = Executors.newSingleThreadExecutor()
    private val thumbnails = Executors.newFixedThreadPool(2)
    private val documents = Executors.newSingleThreadExecutor()
    private val prefs by lazy { getSharedPreferences("album",0) }
    private val reader by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }
    private val classifier by lazy { PhotoClassifier(reader) }
    private var pending: MethodChannel.Result? = null
    private var pendingTag = ""
    private val full = if(Build.VERSION.SDK_INT>=33) "android.permission.READ_MEDIA_IMAGES" else "android.permission.READ_EXTERNAL_STORAGE"
    private val some = "android.permission.READ_MEDIA_VISUAL_USER_SELECTED"
    private fun access() = when {
        checkSelfPermission(full)==0 -> 2
        Build.VERSION.SDK_INT>=34 && checkSelfPermission(some)==0 -> 1
        else -> 0
    }
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        // Flutter draws the same mark on its first frame; avoid fading between identical logos.
        if(Build.VERSION.SDK_INT>=31) splashScreen.setOnExitAnimationListener { it.remove() }
    }

    override fun configureFlutterEngine(engine:FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger,"quaterno").setMethodCallHandler { call,r ->
            when(call.method){
                "allow","pick","pickCover","pickSchedule" -> {
                    if(pending!=null) { r.error("busy","Espera",null); return@setMethodCallHandler }
                    pending=r
                    pendingTag = if (call.method == "pick") (call.arguments as? String).orEmpty() else ""
                    if(call.method=="allow") requestPermissions(if(Build.VERSION.SDK_INT>=34) arrayOf(full,some) else arrayOf(full),701)
                    else startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply{
                        type=if(call.method=="pickSchedule") "application/pdf" else "image/*"; addCategory(Intent.CATEGORY_OPENABLE); putExtra(Intent.EXTRA_LOCAL_ONLY,true)
                    },when(call.method) { "pickCover" -> 703; "pickSchedule" -> 704; else -> 702 })
                }
                "getTheme" -> r.success(prefs.getString("appearance", null))
                "setTheme" -> {
                    val theme = call.arguments as? String
                    if (theme == "paper" || theme == "ink") {
                        prefs.edit().putString("appearance", theme).apply()
                        r.success(null)
                    } else r.error("invalid_theme", "Unknown theme", null)
                }
                "settings" -> r.success(prefs.getString("settings","{}"))
                "save" -> { prefs.edit().putString("settings",call.arguments as String).apply(); r.success(null) }
                "rename" -> {
                    val old = call.argument<String>("old")
                    val name = call.argument<String>("name")
                    val settings = call.argument<String>("settings")
                    if (old.isNullOrBlank() || name.isNullOrBlank() || name == "!" || settings == null) {
                        r.error("rename", "Nombre inválido", null)
                    } else {
                        val edit = prefs.edit().putString("settings", settings)
                        for ((key, value) in prefs.all) {
                            if (key.startsWith("tag") && value == old) edit.putString(key, name)
                        }
                        edit.apply()
                        r.success(null)
                    }
                }
                "deleteSubjects" -> {
                    val names = call.argument<List<String>>("names").orEmpty()
                    val settings = call.argument<String>("settings")
                    if (names.isEmpty() || names.any { it.isBlank() } || settings == null) {
                        r.error("delete", "Nombre inválido", null)
                    } else {
                        // One commit: their photos stay in Quaterno, without a subject.
                        val edit = prefs.edit().putString("settings", settings)
                        for ((key, value) in prefs.all) {
                            if (key.startsWith("tag") && value in names) edit.putString(key, "")
                        }
                        for (id in call.argument<List<String>>("ids").orEmpty()) edit.putString("tag$id", "")
                        edit.apply()
                        r.success(null)
                    }
                }
                "tag" -> {
                    val key=call.argument<String>("id")!!
                    prefs.edit().putString("tag$key",call.argument<String>("tag")).apply()
                    r.success(null)
                }
                else -> (if(call.method=="image") thumbnails else queue).execute {
                    try{
                        r.success(when(call.method){
                            "scan" -> scan(
                                ClassSchedule(call.argument<List<Map<String, Any?>>>("slots").orEmpty()),
                                call.argument<List<String>>("skipSources").orEmpty().toSet()
                            )
                            "image" -> readPhoto(
                                Uri.parse(call.argument<String>("id")),
                                call.argument<Int>("size")!!
                            )
                            else -> null
                        })
                    }catch(e:Exception){r.error("media",e.javaClass.simpleName,null)}
                }
            }
        }
    }
    override fun onRequestPermissionsResult(code:Int,p:Array<out String>,g:IntArray){
        super.onRequestPermissionsResult(code,p,g)
        if(code==701){pending?.success(access()); pending=null}
    }
    override fun onActivityResult(code:Int,result:Int,data:Intent?){
        super.onActivityResult(code,result,data)
        if(code==704){
            val response=pending
            pending=null
            val uri=data?.data
            if(result!=RESULT_OK || uri==null){ response?.success(null); return }
            documents.execute {
                try { response?.success(readSchedule(uri)) }
                catch(e:Exception){ response?.error("schedule", "No se pudo leer el PDF. Comprueba que sea un horario del Tec sin contraseña.", null) }
            }
            return
        }
        if(code==703){
            val response=pending
            pending=null
            val uri=data?.data
            if(result!=RESULT_OK || uri==null){ response?.success(null); return }
            thumbnails.execute {
                try {
                    val b=bitmap(uri,512)
                    val bytes=try {
                        java.io.ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG,82,it); it.toByteArray() }
                    } finally { b.recycle() }
                    response?.success(bytes)
                } catch(e:Exception){ response?.error("cover", "No se pudo abrir la imagen", null) }
            }
            return
        }
        if(code!=702)return
        val uri=data?.data
        try{
            if(result==RESULT_OK && uri!=null){
                contentResolver.takePersistableUriPermission(uri,Intent.FLAG_GRANT_READ_URI_PERMISSION)
                val canonical=runCatching{MediaStore.getMediaUri(this,uri)}.getOrNull() ?: uri
                prefs.edit().putString("manual$canonical",uri.toString()).putString("tag$canonical",pendingTag).apply()
            }
            pending?.success(null)
        }catch(e:Exception){pending?.error("pick","Sin acceso",null)}
        pending=null
        pendingTag=""
    }
    override fun onDestroy(){
        queue.shutdown()
        thumbnails.shutdown()
        documents.shutdown()
        super.onDestroy()
    }
    // The selected PDF is processed locally, with bounded size/pages. The
    // temporary copy makes document-provider streams seekable and is removed.
    private fun readSchedule(uri:Uri): Map<String,Any> {
        val expiredBefore = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
        cacheDir.listFiles()?.filter {
            it.isFile && it.name.startsWith("schedule-") &&
                it.extension == "pdf" && it.lastModified() < expiredBefore
        }?.forEach { it.delete() }
        val temp=File.createTempFile("schedule-", ".pdf", cacheDir)
        try {
            contentResolver.openInputStream(uri)?.use { input ->
                temp.outputStream().use { output ->
                    val buffer=ByteArray(8192)
                    var total=0L
                    while(true){
                        val n=input.read(buffer)
                        if(n<0) break
                        total+=n
                        require(total<=20L*1024*1024)
                        output.write(buffer,0,n)
                    }
                }
            } ?: error("Unreadable document")
            val text=StringBuilder()
            var usedOcr=false
            val descriptor=ParcelFileDescriptor.open(temp,ParcelFileDescriptor.MODE_READ_ONLY)
            val renderer=try { PdfRenderer(descriptor) } catch(e:Exception){descriptor.close();throw e}
            renderer.use { pdf ->
                require(pdf.pageCount in 1..30)
                for(i in 0 until pdf.pageCount){
                    pdf.openPage(i).use { page ->
                        val extracted=if(Build.VERSION.SDK_INT>=35)
                            page.textContents.joinToString("\n") { it.text }
                        else ""
                        if(extracted.isNotBlank()) {
                            text.appendLine(extracted)
                        } else {
                            usedOcr=true
                            val scale=2400.0/maxOf(page.width,page.height)
                            val bmp=Bitmap.createBitmap(maxOf(1,(page.width*scale).toInt()),maxOf(1,(page.height*scale).toInt()),Bitmap.Config.ARGB_8888)
                            try {
                                bmp.eraseColor(Color.WHITE)
                                page.render(bmp,null,null,PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                val result=Tasks.await(reader.process(InputImage.fromBitmap(bmp,0)))
                                text.appendLine(result.text)
                            } finally { bmp.recycle() }
                        }
                        require(text.length<=250000)
                    }
                }
            }
            return mapOf("text" to text.toString(), "ocr" to usedOcr)
        } finally { temp.delete() }
    }

    private fun readPhoto(uri: Uri, size: Int): ByteArray {
        val photo = if (size <= 720) {
            try {
                contentResolver.loadThumbnail(uri, Size(size, size), null)
            } catch (e: Exception) {
                when (e) {
                    is IOException, is UnsupportedOperationException,
                    is IllegalArgumentException, is SecurityException -> bitmap(uri, size)
                    else -> throw e
                }
            }
        } else bitmap(uri, size)
        return try {
            ByteArrayOutputStream().use {
                check(photo.compress(Bitmap.CompressFormat.JPEG, 90, it))
                it.toByteArray()
            }
        } finally {
            photo.recycle()
        }
    }

    private fun bitmap(uri:Uri,size:Int)=ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver,uri)){decoder,info,_ ->
        decoder.allocator=ImageDecoder.ALLOCATOR_SOFTWARE
        val w=info.size.width; val h=info.size.height
        val scale=minOf(1.0,size.toDouble()/maxOf(w,h))
        decoder.setTargetSize(maxOf(1,(w*scale).toInt()),maxOf(1,(h*scale).toInt()))
    }

    /** Camera photos taken during a class, plus the ones added by hand. */
    private fun scan(schedule: ClassSchedule, skipSources: Set<String>): Map<String, Any> {
        val items = mutableListOf<Map<String, Any>>()
        val seen = mutableSetOf<String>()
        val failedSources = mutableSetOf<String>()
        var processed = 0
        var remaining = 0

        fun add(id: String, src: String, time: Long, version: Long, screen: Boolean, added: Long = 0) {
            if (src in skipSources || src in failedSources || !seen.add(id)) return
            val tag = prefs.getString("tag$id", null)
            if (tag == "!") return
            val suggested = if (tag == null) schedule.subject(time) ?: return else ""
            val key = "v7:$id:$version"
            var state = if (tag != null) NOTE else prefs.getInt(key, UNCLASSIFIED)
            if (state < EXCLUDED) {
                if (processed >= SCAN_BATCH) {
                    remaining++
                    return
                }
                processed++
                try {
                    state = if (screen) EXCLUDED else {
                        val image = bitmap(Uri.parse(src), CLASSIFICATION_SIZE)
                        try {
                            classifier.classify(image)
                        } finally {
                            image.recycle()
                        }
                    }
                    prefs.edit().putInt(key, state).apply()
                } catch (e: Exception) {
                    // Retry in a later sync, without caching a false rejection.
                    failedSources.add(src)
                    return
                }
            }
            if (state > EXCLUDED) {
                // A conflicting schedule requires confirmation, even for a clear note.
                if (tag == null && suggested.isEmpty()) state = REVIEW
                items.add(mapOf(
                    "id" to id, "src" to src, "time" to (time.takeIf { it > 0 } ?: added), "version" to version,
                    "state" to state, "tag" to (tag ?: ""), "fixed" to (tag != null),
                    "suggested" to suggested
                ))
            }
        }

        for ((key, value) in prefs.all) {
            if (!key.startsWith("manual")) continue
            val src = value.toString()
            if (src in skipSources || src in failedSources) continue
            val uri = Uri.parse(src)
            runCatching {
                contentResolver.openFileDescriptor(uri, "r")!!.close()
                val time = runCatching {
                    contentResolver.query(uri, arrayOf("datetaken"), null, null, null)?.use {
                        if (it.moveToFirst()) it.getLong(0) else 0L
                    }
                }.getOrNull() ?: 0L
                add(key.drop(6), uri.toString(), time, 0, false)
            }.onFailure { failedSources.add(src) }
        }

        val base = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        if (access() > 0) {
            contentResolver.query(
                base,
                arrayOf("_id", "datetaken", "date_added", "date_modified", "relative_path", "_display_name"),
                "relative_path LIKE ? OR relative_path LIKE ?",
                arrayOf("DCIM/%", "Pictures/Camera/%"),
                "date_added DESC"
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val path = cursor.getString(4)?.lowercase().orEmpty()
                    val name = cursor.getString(5)?.lowercase().orEmpty()
                    val screen = Regex("screenshot|captura de pantalla|screen_shot").containsMatchIn(path + name)
                    if (!screen && !path.contains("/camera/") && path != "dcim/" && !path.contains("opencamera")) continue
                    val id = ContentUris.withAppendedId(base, cursor.getLong(0)).toString()
                    val time = cursor.getLong(1)
                    add(id, id, time, cursor.getLong(3), screen, cursor.getLong(2) * 1000)
                }
            }
        }
        return mapOf(
            "access" to access(), "items" to items, "remaining" to remaining,
            "errors" to failedSources.size, "failedSources" to failedSources.toList()
        )
    }
}
