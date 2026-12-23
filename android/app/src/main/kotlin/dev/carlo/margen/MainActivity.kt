package dev.carlo.margen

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
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import java.util.concurrent.Executors

private const val EXCLUDED = 0
private const val REVIEW = 1
private const val NOTE = 2
private const val UNCLASSIFIED = -1
private const val SCAN_BATCH = 4
private const val CLASSIFICATION_SIZE = 512
private const val ANALYSIS_GRID = 180

class MainActivity : FlutterActivity() {
    private val queue = Executors.newSingleThreadExecutor()
    private val thumbnails = Executors.newFixedThreadPool(2)
    private val documents = Executors.newSingleThreadExecutor()
    private val prefs by lazy { getSharedPreferences("album",0) }
    private val labeler by lazy { ImageLabeling.getClient(ImageLabelerOptions.Builder().setConfidenceThreshold(0.05f).build()) }
    private val reader by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }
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
        MethodChannel(engine.dartExecutor.binaryMessenger,"margen").setMethodCallHandler { call,r ->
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
                "tag" -> {
                    val key=call.argument<String>("id")!!
                    prefs.edit().putString("tag$key",call.argument<String>("tag")).apply()
                    r.success(null)
                }
                else -> (if(call.method=="image") thumbnails else queue).execute {
                    try{
                        r.success(when(call.method){
                            "scan" -> scan(ClassSchedule(call.argument<List<Map<String, Any?>>>("slots").orEmpty()))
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

    // Remove gradual lighting changes, keeping dark ink on light surfaces or light ink on dark boards.
    // Integral image makes each local average O(1); never modifies the source photo.
    private fun gray(c:Int)=(77*Color.red(c)+150*Color.green(c)+29*Color.blue(c)) shr 8
    private fun integralGray(pixels:IntArray,w:Int,h:Int):IntArray {
        val stride=w+1
        val out=IntArray(stride*(h+1))
        for(y in 0 until h){
            var row=0
            for(x in 0 until w){
                row+=gray(pixels[y*w+x])
                out[(y+1)*stride+x+1]=out[y*stride+x+1]+row
            }
        }
        return out
    }
    private fun localMean(integral:IntArray,w:Int,h:Int,x:Int,y:Int,radius:Int):Int {
        val x0=maxOf(0,x-radius); val y0=maxOf(0,y-radius)
        val x1=minOf(w,x+radius+1); val y1=minOf(h,y+radius+1); val stride=w+1
        return (integral[y1*stride+x1]-integral[y0*stride+x1]-integral[y1*stride+x0]+integral[y0*stride+x0])/((x1-x0)*(y1-y0))
    }
    private fun faintSurface(pixels:IntArray):Boolean {
        // Broad, low-saturation areas with subtle local strokes can be a whiteboard or paper.
        // It is a candidate for review, not proof of an academic image.
        val n=ANALYSIS_GRID; val count=pixels.size
        val sat = pixels.count { c ->
            val r=Color.red(c); val g=Color.green(c); val b=Color.blue(c)
            maxOf(r,g,b)-minOf(r,g,b)<45
        }
        if(sat<count*0.80)return false
        val brightness=pixels.sumOf{gray(it)}/count
        if(brightness !in 90..190)return false
        val integral=integralGray(pixels,n,n)
        var flat=0; var weakInk=0
        for(y in 0 until n)for(x in 0 until n){
            val difference=kotlin.math.abs(gray(pixels[y*n+x])-localMean(integral,n,n,x,y,4))
            if(difference<6)flat++
            if(difference in 5..32)weakInk++
        }
        return flat>=count*0.66 && weakInk>=count*0.025
    }
    private fun adaptiveContrast(b:Bitmap):Bitmap {
        val w=b.width;val h=b.height
        val pixels=IntArray(w*h); b.getPixels(pixels,0,w,0,0,w,h)
        val integral=integralGray(pixels,w,h)
        val radius=maxOf(4,minOf(w,h)/45)
        val polarity=if(pixels.sumOf{gray(it)}/pixels.size>95)1 else -1
        for(y in 0 until h)for(x in 0 until w){
            val i=y*w+x
            val delta=(gray(pixels[i])-localMean(integral,w,h,x,y,radius))*polarity
            val ink=(240+minOf(0,delta+3)*10).coerceIn(0,255)
            pixels[i]=Color.rgb(ink,ink,ink)
        }
        return Bitmap.createBitmap(pixels,w,h,Bitmap.Config.ARGB_8888)
    }


    // Label images first; OCR is reserved for ambiguous text-bearing surfaces.
    private fun classify(bitmap: Bitmap): Int {
        val scaled = Bitmap.createScaledBitmap(bitmap, ANALYSIS_GRID, ANALYSIS_GRID, true)
        val pixels = IntArray(ANALYSIS_GRID * ANALYSIS_GRID)
        scaled.getPixels(pixels, 0, ANALYSIS_GRID, 0, 0, ANALYSIS_GRID, ANALYSIS_GRID)
        if (scaled !== bitmap) scaled.recycle()

        val faint = faintSurface(pixels)
        var paper = 0
        var board = 0
        var rows = 0
        var dense = 0
        for (y in 0 until ANALYSIS_GRID) {
            var edges = 0
            var previousGreen = 0
            for (x in 0 until ANALYSIS_GRID) {
                val color = pixels[y * ANALYSIS_GRID + x]
                val r = Color.red(color)
                val g = Color.green(color)
                val b = Color.blue(color)
                if (minOf(r, g, b) > 155 && maxOf(r, g, b) - minOf(r, g, b) < 51) paper++
                if (g < 130 && g >= r && g + 15 >= b) board++
                if (x > 0 && kotlin.math.abs(previousGreen - g) > 32) edges++
                previousGreen = g
            }
            if (edges >= 6) rows++
            if (edges >= 12) dense++
        }

        val surface = paper > 14580 || board > 15876
        val written = faint || rows >= 6
        val neutral = pixels.count { color ->
            val r = Color.red(color)
            val g = Color.green(color)
            val b = Color.blue(color)
            maxOf(r, g, b) - minOf(r, g, b) < 45
        }.toDouble() / pixels.size
        val mean = pixels.sumOf { gray(it) } / pixels.size
        val sum = integralGray(pixels, ANALYSIS_GRID, ANALYSIS_GRID)
        var ink = 0
        for (y in 0 until ANALYSIS_GRID) for (x in 0 until ANALYSIS_GRID) {
            val delta = (
                gray(pixels[y * ANALYSIS_GRID + x]) -
                    localMean(sum, ANALYSIS_GRID, ANALYSIS_GRID, x, y, 4)
                ) * (if (mean > 95) 1 else -1)
            if (delta < -7) ink++
        }
        val inkDensity = ink.toDouble() / pixels.size
        val labels = Tasks.await(labeler.process(InputImage.fromBitmap(bitmap, 0)))
        fun confidence(vararg indices: Int) =
            labels.filter { it.index in indices }.maxOfOrNull { it.confidence } ?: 0f
        val boardScore = confidence(160, 169)
        val paperScore = confidence(273)
        val slideScore = confidence(190, 307, 299)
        val negativeScore = confidence(46, 73, 149, 118, 277, 360, 351, 181, 184, 234, 287, 240, 267, 315, 236, 215)

        // A sparse screen can resemble paper, so check that conflict using OCR.
        val screenConflict = confidence(121, 324) >= .28f && paperScore >= .65f && inkDensity < .06 && !faint
        val textCandidate = screenConflict ||
            (surface && neutral >= .75 && rows >= 10 && inkDensity in .045..0.16) ||
            (board > 15876 && mean < 100 && rows >= 10 && inkDensity >= .01) ||
            (faint && rows >= 6 && inkDensity >= .012)

        return when {
            boardScore >= .45f && written -> NOTE
            paperScore >= .65f && !screenConflict && (surface || faint) && rows >= 10 && negativeScore < .55f -> NOTE
            slideScore >= .55f && (boardScore >= .20f || paperScore >= .20f) && written -> NOTE
            negativeScore >= .55f && boardScore < .25f && paperScore < .65f && !faint -> EXCLUDED
            textCandidate -> {
                val enhanced = if (faint) adaptiveContrast(bitmap) else bitmap
                val lines = try {
                    Tasks.await(reader.process(InputImage.fromBitmap(enhanced, 0)))
                        .textBlocks.flatMap { it.lines }.map { it.text }
                } finally {
                    if (enhanced !== bitmap) enhanced.recycle()
                }
                val meaningful = lines.count { line -> line.count { it.isLetterOrDigit() } >= 4 }
                val content = lines.joinToString(" ")
                val looksLikeInterface = Regex(
                    "mensajes|ajustes|notificaciones|whatsapp|enviar mensaje|followers|likes|buscar conversaciones",
                    RegexOption.IGNORE_CASE
                ).containsMatchIn(content)
                val maths = content.any { it in "=∑√∫" }
                when {
                    looksLikeInterface -> EXCLUDED
                    meaningful >= 3 && (maths || meaningful >= 5) -> NOTE
                    else -> REVIEW
                }
            }
            faint || boardScore >= .20f || paperScore >= .20f || slideScore >= .35f -> REVIEW
            surface && rows >= 10 || rows >= 25 || dense >= 3 -> REVIEW
            else -> EXCLUDED
        }
    }

    private fun scan(schedule: ClassSchedule): Map<String, Any> {
        val items = mutableListOf<Map<String, Any>>()
        val seen = mutableSetOf<String>()
        var failures = 0
        var processed = 0
        var remaining = 0

        fun add(id: String, src: String, time: Long, version: Long, screen: Boolean, added: Long = 0) {
            if (!seen.add(id)) return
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
                            classify(image)
                        } finally {
                            image.recycle()
                        }
                    }
                    prefs.edit().putInt(key, state).apply()
                } catch (e: Exception) {
                    // Failed reads must be retried instead of cached as rejections.
                    failures++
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
            val uri = Uri.parse(value.toString())
            runCatching {
                contentResolver.openFileDescriptor(uri, "r")!!.close()
                val time = runCatching {
                    contentResolver.query(uri, arrayOf("datetaken"), null, null, null)?.use {
                        if (it.moveToFirst()) it.getLong(0) else 0L
                    }
                }.getOrNull() ?: 0L
                add(key.drop(6), uri.toString(), time, 0, false)
            }.onFailure { failures++ }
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
        return mapOf("access" to access(), "items" to items, "remaining" to remaining, "errors" to failures)
    }
}
