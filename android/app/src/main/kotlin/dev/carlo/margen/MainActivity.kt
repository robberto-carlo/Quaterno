package dev.carlo.margen

import android.content.*
import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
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
                            "scan" -> scan()
                            "image" -> {
                                val uri=Uri.parse(call.argument<String>("id"))
                                val size=call.argument<Int>("size")!!
                                val b=if(size<=720) {
                                    try { contentResolver.loadThumbnail(uri,android.util.Size(size,size),null) }
                                    catch(e:java.io.IOException) { bitmap(uri,size) }
                                    catch(e:UnsupportedOperationException) { bitmap(uri,size) }
                                    catch(e:IllegalArgumentException) { bitmap(uri,size) }
                                    catch(e:SecurityException) { bitmap(uri,size) }
                                } else bitmap(uri,size)
                                try {
                                    java.io.ByteArrayOutputStream().use { b.compress(Bitmap.CompressFormat.JPEG,90,it); it.toByteArray() }
                                } finally { b.recycle() }
                            }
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
        val n=180; val count=pixels.size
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


    // Fast classification: use semantic image labels, not transcription. The local luminance
    // threshold protects faint paper/board candidates; the original photo is always displayed.
    private fun classify(b:Bitmap,id:String):Int {
        val s=Bitmap.createScaledBitmap(b,180,180,true)
        val pixels=IntArray(180*180);s.getPixels(pixels,0,180,0,0,180,180)
        if(s!==b)s.recycle()
        val faint=faintSurface(pixels)
        var paper=0;var board=0;var rows=0;var dense=0
        for(y in 0..179){
            var edges=0;var prev=0
            for(x in 0..179){
                val c=pixels[y*180+x]
                val r=Color.red(c);val g=Color.green(c);val blue=Color.blue(c)
                if(minOf(r,g,blue)>155 && maxOf(r,g,blue)-minOf(r,g,blue)<51)paper++
                if(g<130 && g>=r && g+15>=blue)board++
                if(x>0 && kotlin.math.abs(prev-g)>32)edges++
                prev=g
            }
            if(edges>=6)rows++
            if(edges>=12)dense++
        }
        val surface=paper>14580 || board>15876
        val written=faint || rows>=6
        val neutral=pixels.count{c -> maxOf(Color.red(c),Color.green(c),Color.blue(c))-minOf(Color.red(c),Color.green(c),Color.blue(c))<45}.toDouble()/pixels.size
        val mean=pixels.sumOf{gray(it)}/pixels.size
        val sum=integralGray(pixels,180,180)
        var ink=0
        for(y in 0..179)for(x in 0..179){
            val delta=(gray(pixels[y*180+x])-localMean(sum,180,180,x,y,4))*(if(mean>95)1 else -1)
            if(delta < -7)ink++
        }
        val inkDensity=ink.toDouble()/pixels.size
        val labels=runCatching{Tasks.await(labeler.process(InputImage.fromBitmap(b,0)))}.getOrElse{emptyList()}
        fun confidence(vararg indices:Int)=labels.filter{it.index in indices}.maxOfOrNull{it.confidence}?:0f
        val boardScore=confidence(160,169)
        val paperScore=confidence(273)
        val slideScore=confidence(190,307,299)
        val negativeScore=confidence(46,73,149,118,277,360,351,181,184,234,287,240,267,315,236,215)
        // A sparse text screen can look like a sheet of paper. Use OCR to check that conflict;
        // sparse geometric marks or busy natural textures can stay in review without expensive OCR.
        val screenConflict=confidence(121,324)>=.28f && paperScore>=.65f && inkDensity<.06 && !faint
        val textCandidate=screenConflict || (surface && neutral>=.75 && rows>=10 && inkDensity in .045..0.16) ||
            (board>15876 && mean<100 && rows>=10 && inkDensity>=.01) ||
            (faint && rows>=6 && inkDensity>=.012)
        var ocr=false
        var lineCount=0
        val state=when{
            boardScore>=.45f && written -> 2
            paperScore>=.65f && !screenConflict && (surface || faint) && rows>=10 && negativeScore<.55f -> 2
            slideScore>=.55f && (boardScore>=.20f || paperScore>=.20f) && written -> 2
            negativeScore>=.55f && boardScore<.25f && paperScore<.65f && !faint -> 0
            textCandidate -> {
                ocr=true
                val enhanced=if(faint)adaptiveContrast(b) else b
                val lines=try{
                    runCatching{Tasks.await(reader.process(InputImage.fromBitmap(enhanced,0))).textBlocks.flatMap{it.lines}.map{it.text}}.getOrDefault(emptyList())
                }finally{if(enhanced!==b)enhanced.recycle()}
                lineCount=lines.size
                val meaningful=lines.count{line->line.count{it.isLetterOrDigit()}>=4}
                val content=lines.joinToString(" ")
                val ui=Regex("mensajes|ajustes|notificaciones|whatsapp|enviar mensaje|followers|likes|buscar conversaciones",RegexOption.IGNORE_CASE).containsMatchIn(content)
                val maths=content.any{it in "=∑√∫"}
                when{
                    ui -> 0
                    meaningful>=3 && (maths || meaningful>=5) -> 2
                    else -> 1
                }
            }
            faint || boardScore>=.20f || paperScore>=.20f || slideScore>=.35f -> 1
            surface && rows>=10 || rows>=25 || dense>=3 -> 1
            else -> 0
        }
        if(applicationInfo.flags and 2!=0)android.util.Log.i("MargenLabels","$id state=$state ocr=$ocr lines=$lineCount faint=$faint surface=$surface rows=$rows ink=$inkDensity "+labels.sortedByDescending{it.confidence}.take(12).joinToString(","){it.index.toString()+":"+it.text+":"+it.confidence})
        return state
    }
    private fun scan():Map<String,Any>{
        val began=android.os.SystemClock.elapsedRealtime()
        val items=mutableListOf<Map<String,Any>>()
        val seen=mutableSetOf<String>()
        var failures=0
        var processed=0
        var remaining=0
        fun add(id:String,src:String,time:Long,version:Long,screen:Boolean){
            if(!seen.add(id))return
            val tag=prefs.getString("tag$id",null)
            if(tag=="!")return
            val key="v7:$id:$version"
            var state=if(tag!=null)2 else prefs.getInt(key,-1)
            if(state<0){
                if(processed>=4){remaining++;return}
                processed++
                val start=android.os.SystemClock.elapsedRealtime()
                try{
                    state=if(screen)0 else bitmap(Uri.parse(src),512).let{try{classify(it,id)}finally{it.recycle()}}
                    prefs.edit().putInt(key,state).apply()
                    if(applicationInfo.flags and 2 !=0) android.util.Log.i("MargenQA","$id $state "+(android.os.SystemClock.elapsedRealtime()-start))
                }catch(e:Exception){failures++;return}
            }
            if(state>0)items.add(mapOf("id" to id,"src" to src,"time" to time,"version" to version,"state" to state,"tag" to (tag?:""),"fixed" to (tag!=null)))
        }
        for((k,v) in prefs.all)if(k.startsWith("manual")){
            val u=Uri.parse(v.toString())
            runCatching{
                contentResolver.openFileDescriptor(u,"r")!!.close()
                val t=runCatching{contentResolver.query(u,arrayOf("datetaken"),null,null,null)?.use{if(it.moveToFirst())it.getLong(0) else 0L}}.getOrNull()?:0L
                add(k.drop(6),u.toString(),t,0,false)
            }.onFailure{failures++}
        }
        val base=MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        if(access()>0)contentResolver.query(base,arrayOf("_id","datetaken","date_added","date_modified","relative_path","_display_name"),
            "relative_path LIKE ? OR relative_path LIKE ?",arrayOf("DCIM/%","Pictures/Camera/%"),"date_added DESC")?.use{c->
            while(c.moveToNext()){
                val path=c.getString(4).lowercase()
                val screen=Regex("screenshot|captura de pantalla|screen_shot").containsMatchIn(path+c.getString(5).lowercase())
                if(!screen && !path.contains("/camera/") && path!="dcim/" && !path.contains("opencamera"))continue
                val id=ContentUris.withAppendedId(base,c.getLong(0)).toString()
                add(id,id,c.getLong(1).takeIf{it>0}?:c.getLong(2)*1000,c.getLong(3),screen)
            }
        }
        if(applicationInfo.flags and 2 !=0) android.util.Log.i("MargenScan","processed=$processed remaining=$remaining ms="+(android.os.SystemClock.elapsedRealtime()-began))
        return mapOf("access" to access(),"items" to items,"remaining" to remaining,"errors" to failures)
    }
}



