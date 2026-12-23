package dev.carlo.quaterno

import android.graphics.Bitmap
import android.graphics.Color
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.text.TextRecognizer

// States of a photo, shared with Flutter.
internal const val EXCLUDED = 0
internal const val REVIEW = 1
internal const val NOTE = 2
private const val ANALYSIS_GRID = 180

/** Decides on the device whether a photo is a class note. */
internal class PhotoClassifier(private val reader: TextRecognizer) {
    private val labeler by lazy { ImageLabeling.getClient(ImageLabelerOptions.Builder().setConfidenceThreshold(0.05f).build()) }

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
    fun classify(bitmap: Bitmap): Int {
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
}
