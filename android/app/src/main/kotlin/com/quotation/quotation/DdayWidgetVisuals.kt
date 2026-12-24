package com.quotation.quotation

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.media.ExifInterface
import android.os.Build
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.util.TypedValue
import androidx.core.content.res.ResourcesCompat
import java.text.SimpleDateFormat
import java.time.LocalDate
import java.util.Date
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Shared drawables/bitmaps for the D-Day home widget. */
object DdayWidgetVisuals {
  // Same as Flutter [AppCharacter._femaleFileOrder] → character (n).png.
  private val femaleFileIndex = mapOf(
    76 to 1, 71 to 2, 72 to 3, 73 to 4, 74 to 5, 75 to 6, 1 to 7, 77 to 8,
    65 to 9, 78 to 10, 3 to 11, 64 to 12, 6 to 13, 5 to 14, 4 to 15, 2 to 16,
    13 to 17, 7 to 18, 8 to 19, 9 to 20, 10 to 21, 12 to 22, 14 to 23, 15 to 24,
    16 to 25, 17 to 26, 18 to 27, 19 to 28, 20 to 29, 21 to 30, 22 to 31, 23 to 32,
    24 to 33, 25 to 34, 26 to 35, 27 to 36, 28 to 37, 29 to 38, 30 to 39, 31 to 40,
    32 to 41, 33 to 42, 34 to 43, 35 to 44, 36 to 45, 37 to 46, 38 to 47, 39 to 48,
    40 to 49, 41 to 50, 42 to 51, 43 to 52, 44 to 53, 45 to 54, 46 to 55, 47 to 56,
    48 to 57, 49 to 58, 50 to 59, 51 to 60, 52 to 61, 53 to 62, 54 to 63, 55 to 64,
    56 to 65, 57 to 66, 58 to 67, 59 to 68, 60 to 69, 61 to 70, 63 to 71, 66 to 72,
    67 to 73, 68 to 74, 69 to 75, 70 to 76,
    79 to 77,
  )

  // Same as Flutter [AppCharacter._maleFileOrder] → character (n).png.
  private val maleFileIndex = mapOf(
    40 to 1, 41 to 2, 42 to 3, 43 to 4, 44 to 5, 45 to 6, 46 to 7,
    1 to 8, 2 to 9, 3 to 10, 4 to 11, 5 to 12, 6 to 13, 7 to 14, 8 to 15, 9 to 16,
    10 to 17, 11 to 18, 12 to 19, 13 to 20, 14 to 21, 15 to 22, 16 to 23, 17 to 24,
    18 to 25, 19 to 26, 20 to 27, 21 to 28, 22 to 29, 23 to 30, 24 to 31, 25 to 32,
    26 to 33, 27 to 34, 29 to 35, 30 to 36, 31 to 37, 32 to 38, 33 to 39, 34 to 40,
    35 to 41, 36 to 42, 37 to 43, 38 to 44, 39 to 45,
    47 to 46,
    48 to 47,
  )

  fun drawableFor(characterId: String): Int {
    return if (characterId == "bul") R.drawable.character_bul else R.drawable.character
  }

  /**
   * A character made from a photo ("my_…"): the PNG Flutter downloaded into
   * its support folder (getApplicationSupportDirectory = filesDir on
   * Android). Null until it is there; the default sprite stands in.
   */
  fun myCharacterFile(context: Context, characterId: String): String? {
    if (!characterId.startsWith("my_")) return null
    val file = java.io.File(context.filesDir, "my_characters/$characterId.png")
    return if (file.exists()) file.absolutePath else null
  }

  /** Flutter asset for a shop character. Falls back to the default sprite. */
  fun assetFor(characterId: String): String {
    if (characterId.startsWith("m")) {
      val n = characterId.removePrefix("m").toIntOrNull()
      val file = maleFileIndex[n]
      if (file != null) {
        return "assets/images/character/man/character ($file).png"
      }
    }
    if (characterId.startsWith("c")) {
      val n = characterId.removePrefix("c").toIntOrNull()
      // Display-order file index; ids stay stable with the art.
      val file = femaleFileIndex[n]
      if (file != null) {
        return "assets/images/character/woman/character ($file).png"
      }
    }
    // Christmas pack: x1 … x8 are christmas/01.png … 08.png.
    if (characterId.startsWith("x")) {
      val n = characterId.removePrefix("x").toIntOrNull()
      if (n != null && n in 1..99) {
        return "assets/images/character/christmas/%02d.png".format(n)
      }
    }
    if (characterId == "e1") return "assets/images/character/shareEvent/01.png"
    if (characterId == "bul") return "assets/images/character/woman/character (1).png"
    return "assets/images/character/woman/character.png"
  }

  /** Same cell grid as Flutter [TogetherWidgetSize]. */
  fun cellsForSize(sizeId: String): Pair<Int, Int> {
    return when (sizeId) {
      "s33", "sq", "s22" -> 3 to 3
      "s43", "xl", "s24" -> 4 to 3
      "s32", "m", "s23" -> 3 to 2
      "tall" -> 2 to 3
      "s" -> 2 to 2
      else -> 4 to 2 // s42 / l
    }
  }

  /** Android docs minimum: 70 × cells − 30. */
  fun spanDp(cells: Int): Int = 70 * cells - 30

  /**
   * One UI cell span. Same formula as Flutter [TogetherWidgetSize.homeSize]
   * (360dp phone: 4×2 = 301×202, 3×2 = 221×202).
   */
  fun launcherSpanDp(cells: Int, horizontal: Boolean, screenWidthDp: Int): Float {
    val screen = screenWidthDp.coerceIn(320, 480).toFloat()
    val raw =
        if (horizontal) {
          screen * (80 * cells - 19) / 360f
        } else {
          screen * (111 * cells - 20) / 360f
        }
    return raw.coerceAtLeast(8f)
  }

  /**
   * Launcher round-clips every app widget to this radius (API 31+).
   * Our card corners must match or the border gets shaved at the arcs.
   */
  fun systemWidgetCornerPx(context: Context): Float {
    val density = context.resources.displayMetrics.density
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      try {
        return context.resources.getDimension(
            android.R.dimen.system_app_widget_background_radius,
        )
      } catch (_: Exception) {
        // OEM may not expose the dimen
      }
    }
    return 16f * density
  }

  /** Character base scale vs 4×2 — matches Flutter charFactor. */
  fun charFactor(sizeId: String): Float {
    val (cellsW, _) = cellsForSize(sizeId)
    return (cellsW / 4f).coerceIn(0.7f, 1.2f)
  }

  /** Shared Together card aspect (w / h) — matches Flutter TogetherWidgetSize.cardAspect. */
  const val CARD_ASPECT = 2.14f

  /** Largest [CARD_ASPECT] card inside the launcher cell; the rest stays transparent. */
  fun cardSizeDp(cellW: Float, cellH: Float): Pair<Float, Float> =
      if (cellW / cellH > CARD_ASPECT) {
        cellH * CARD_ASPECT to cellH
      } else {
        cellW to cellW / CARD_ASPECT
      }

  /** Corner (dp) the shared design card is laid out with — Flutter defaultCornerDp. */
  const val DESIGN_CORNER_DP = 28

  /** Matches Flutter's iPhone together card (`pixelRatio: 3`). */
  const val WIDGET_PIXELS_PER_DP = 3f

  /**
   * Shared design card (dp) every device lays out on: the 4×2 cell of a 360dp
   * phone fitted to [CARD_ASPECT] (≈301×141). Matches Flutter homeSize, so the
   * widget image is identical on iPhone and Galaxy and just scaled to fit.
   */
  fun designCardDp(sizeId: String): Pair<Float, Float> {
    val (cellW, cellH) = previewSizeDp("square", sizeId, 360)
    return cardSizeDp(cellW, cellH)
  }

  /** Fallback when the launcher has not reported a size yet. Default 4×2. */
  fun previewSizeDp(
      shape: String,
      sizeId: String = "s42",
      screenWidthDp: Int = 360,
  ): Pair<Float, Float> {
    val (cellsW, cellsH) = cellsForSize(sizeId)
    return launcherSpanDp(cellsW, true, screenWidthDp) to
        launcherSpanDp(cellsH, false, screenWidthDp)
  }

  /**
   * Full widget frame matching Flutter [TogetherWidgetPreview] pixel-for-pixel.
   * Shown with ImageView fitCenter so the launcher cannot stretch the aspect ratio.
   */
  fun buildTogetherWidgetBitmap(
      context: Context,
      shape: String,
      widthDp: Float,
      heightDp: Float,
      bgColorArgb: Int = 0,
      bgOpacity: Int = 100,
      bgAssetPath: String? = null,
      textColorArgb: Int = 0xFFF26B8A.toInt(),
      isPixel: Boolean,
      label: String,
      textScale: Int,
      textOffsetX: Int,
      textOffsetY: Int,
      textRotation: Int = 0,
      textFontAsset: String = "",
      meId: String,
      friendId: String,
      meOffsetX: Int,
      meOffsetY: Int,
      friendOffsetX: Int,
      friendOffsetY: Int,
      charScale: Int,
      friendScale: Int,
      sizeCharFactor: Float,
      chars: JSONArray? = null,
      bubbles: JSONArray? = null,
      signs: JSONArray? = null,
      pixelsPerDp: Float = 0f,
  ): Bitmap {
    val deviceDensity = context.resources.displayMetrics.density.coerceAtLeast(0.5f)
    val density = if (pixelsPerDp > 0f) pixelsPerDp else deviceDensity
    val w = (widthDp * density).roundToInt().coerceAtLeast(8)
    val h = (heightDp * density).roundToInt().coerceAtLeast(8)
    val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)

    // No border. Image theme when set; otherwise transparent.
    // Corner stays the same fraction of the card when the bitmap is drawn at 3x.
    val pixelCorner =
        (systemWidgetCornerPx(context) * (density / deviceDensity))
            .coerceAtMost(min(w, h) / 2f)
            .coerceAtLeast(0f)
    val cardRect = RectF(0f, 0f, w.toFloat(), h.toFloat())
    val themeBmp = decodeFlutterAsset(context, bgAssetPath)
    if (themeBmp != null) {
      val clipPath =
          Path().apply {
            addRoundRect(cardRect, pixelCorner, pixelCorner, Path.Direction.CW)
          }
      canvas.save()
      canvas.clipPath(clipPath)
      val paint =
          Paint().apply {
            isFilterBitmap = !isPixel
            isAntiAlias = !isPixel
          }
      val dest = Rect(0, 0, w, h)
      if (isPhotoFile(bgAssetPath)) {
        drawCover(canvas, themeBmp, dest, paint)
      } else {
        canvas.drawBitmap(themeBmp, null, dest, paint)
      }
      // Polaroid: grey frame following the widget's rounded corner, drawn
      // here instead of baked into the picture (square, so the corners cut
      // it). Same as lib/widgets/polaroid_frame.dart.
      if (bgAssetPath?.contains("widget_pastel_11.") == true) {
        val bx = w * 10f / 1100f
        val by = h * 10f / 514f
        val r = (pixelCorner - (bx + by) / 2f).coerceAtLeast(0f)
        val frame =
            Path().apply {
              fillType = Path.FillType.EVEN_ODD
              addRect(cardRect, Path.Direction.CW)
              addRoundRect(
                  RectF(bx, by, w - bx, h - by), r, r, Path.Direction.CW)
            }
        canvas.drawPath(
            frame,
            Paint().apply {
              color = 0xFFCFC6BF.toInt()
              isAntiAlias = true
            })
      }
      canvas.restore()
      themeBmp.recycle()
    }

    val clipPath = Path()
    clipPath.addRoundRect(cardRect, pixelCorner, pixelCorner, Path.Direction.CW)

    val originX = 0f
    val originY = 0f
    val contentW = w.toFloat()
    val contentH = h.toFloat()

    canvas.save()
    canvas.clipPath(clipPath)

    val meScale = (charScale / 100f).coerceIn(0.2f, 3.0f)
    val frScale = (friendScale / 100f).coerceIn(0.2f, 3.0f)
    val meWDp = (72f * sizeCharFactor * meScale).toInt().coerceAtLeast(4)
    val meHDp = (96f * sizeCharFactor * meScale).toInt().coerceAtLeast(5)
    val meW = (meWDp * density).toInt().coerceAtLeast(8)
    val meH = (meHDp * density).toInt().coerceAtLeast(8)
    val friendWDp = (72f * sizeCharFactor * frScale).toInt().coerceAtLeast(4)
    val friendHDp = (96f * sizeCharFactor * frScale).toInt().coerceAtLeast(5)
    val friendW = (friendWDp * density).toInt().coerceAtLeast(8)
    val friendH = (friendHDp * density).toInt().coerceAtLeast(8)
    val charPaint =
        Paint().apply {
          isFilterBitmap = !isPixel
          isAntiAlias = !isPixel
          if (isFilm(bgAssetPath)) colorFilter = ColorMatrixColorFilter(FILM_MATRIX)
        }

    val trimmed = label.trim()
    if (trimmed.isNotEmpty()) {
      val cornerDp = DESIGN_CORNER_DP.toFloat()
      val insetX = max(cornerDp, 16f)
      val insetY = max(cornerDp, 12f)
      val maxLabelPx =
          (contentW - insetX * density * 2f).roundToInt().coerceAtLeast(32)
      val maxLabelHeightPx =
          (contentH - insetY * density * 2f).roundToInt().coerceAtLeast(1)
      val labelBmp =
          buildLabelBitmap(
              context = context,
              text = trimmed,
              textScale = textScale,
              isPixel = isPixel,
              maxWidthPx = maxLabelPx,
              maxHeightPx = maxLabelHeightPx,
              textColorArgb = textColorArgb,
              fontAsset = textFontAsset,
              pixelsPerDp = density,
          )
      val lx = originX + (contentW - labelBmp.width) / 2f + textOffsetX * density
      val ly = originY + (contentH - labelBmp.height) / 2f - textOffsetY * density
      val degrees = ((textRotation % 360) + 360) % 360
      if (degrees != 0) {
        canvas.save()
        canvas.rotate(
            degrees.toFloat(),
            lx + labelBmp.width / 2f,
            ly + labelBmp.height / 2f,
        )
        canvas.drawBitmap(labelBmp, lx, ly, null)
        canvas.restore()
      } else {
        canvas.drawBitmap(labelBmp, lx, ly, null)
      }
      labelBmp.recycle()
    }

    val hasFriend = friendId.isNotBlank()

    if (chars != null && chars.length() > 0) {
      for (i in 0 until chars.length()) {
        val obj = chars.optJSONObject(i) ?: continue
        val id = obj.optString("id").ifBlank { "basic" }
        // Flutter sends the exact asset, so ids it adds later still draw.
        val asset = obj.optString("asset")
        // The king of the day sits on the throne (Flutter TogetherPlaced.places).
        val place = dailyIndex(obj)?.let { obj.optJSONArray("of")?.optJSONObject(it) } ?: obj
        val offsetX = place.optInt("x", 0)
        val offsetY = place.optInt("y", 0)
        // Upper bound matches Flutter widgetChars (400) so large sizes survive.
        // Layout fit (down to 28%) times the person's own size (down to 20%).
        val spriteScale = (place.optInt("s", 100) / 100f).coerceIn(0.04f, 4.0f)
        val spriteWDp = (72f * sizeCharFactor * spriteScale).toInt().coerceAtLeast(4)
        val spriteHDp = (96f * sizeCharFactor * spriteScale).toInt().coerceAtLeast(5)
        val spriteW = (spriteWDp * density).toInt().coerceAtLeast(8)
        val spriteH = (spriteHDp * density).toInt().coerceAtLeast(8)
        val bmp =
            characterBitmap(
                context = context,
                characterId = id,
                assetPath = asset,
                widthDp = spriteWDp,
                heightDp = spriteHDp,
                isPixel = isPixel,
                pixelsPerDp = density,
            )
        // Saved position as-is; the card clip cuts any overflow, like iPhone.
        val left = originX + (4f + offsetX) * density
        val top = originY + contentH - offsetY * density - spriteH
        val degrees = place.optInt("r", 0)
        if (degrees % 360 != 0) {
          canvas.save()
          canvas.rotate(degrees.toFloat(), left + spriteW / 2f, top + spriteH / 2f)
          canvas.drawBitmap(bmp, left, top, charPaint)
          canvas.restore()
        } else {
          canvas.drawBitmap(bmp, left, top, charPaint)
        }
        bmp.recycle()
      }
      drawSigns(context, canvas, signs, contentW, contentH, textFontAsset)
      drawFilmOver(context, canvas, bgAssetPath, w, h, isPixel)
      drawBubbles(
          context,
          canvas,
          bubbles,
          contentW,
          contentH,
          density,
          isPixel,
          textFontAsset,
          textColorArgb,
      )
      canvas.restore()
      return bitmap
    }

    val meBmp =
        characterBitmap(
            context = context,
            characterId = meId,
            widthDp = meWDp,
            heightDp = meHDp,
            isPixel = isPixel,
            pixelsPerDp = density,
        )
    val meLeft = originX + (4f + meOffsetX) * density
    val meTop = originY + contentH - meOffsetY * density - meH
    canvas.drawBitmap(meBmp, meLeft, meTop, charPaint)
    meBmp.recycle()

    if (hasFriend) {
      val friendBmp =
          characterBitmap(
              context = context,
              characterId = friendId,
              widthDp = friendWDp,
              heightDp = friendHDp,
              isPixel = isPixel,
              pixelsPerDp = density,
          )
      val friendLeft = originX + (4f + friendOffsetX) * density
      val friendTop = originY + contentH - friendOffsetY * density - friendH
      canvas.drawBitmap(friendBmp, friendLeft, friendTop, charPaint)
      friendBmp.recycle()
    }

    drawSigns(context, canvas, signs, contentW, contentH, textFontAsset)
    drawFilmOver(context, canvas, bgAssetPath, w, h, isPixel)
    drawBubbles(
        context,
        canvas,
        bubbles,
        contentW,
        contentH,
        density,
        isPixel,
        textFontAsset,
        textColorArgb,
    )
    canvas.restore()
    return bitmap
  }

  // Same numbers as Flutter TogetherBubbleLayout (lib/data/together_bubble.dart).
  private const val BUBBLE_FONT_DP = 12f
  private const val BUBBLE_LINE_HEIGHT = 1.2f
  private const val BUBBLE_PAD_X_DP = 8f
  private const val BUBBLE_PAD_Y_DP = 5f
  // Clean rounded outline (Flutter TogetherBubbleView): soft corners + triangle
  // tail, with anti-aliasing. Bubbles stay clean even when the card is pixel.
  private const val BUBBLE_BORDER_DP = 1.2f
  private const val BUBBLE_CORNER_DP = 10f
  private const val BUBBLE_TAIL_W_DP = 8f
  private const val BUBBLE_TAIL_H_DP = 6f
  private const val BUBBLE_TAIL_INSET_DP = 10f
  private const val BUBBLE_INK = 0xFF2C3340.toInt()

  // The film-camera background: characters fade with the photo, and its light
  // leak and grain lie over them. Same as lib/widgets/film_look.dart.
  private val FILM_MATRIX =
      floatArrayOf(
          0.705f, 0.147f, 0.015f, 0f, 30f,
          0.044f, 0.788f, 0.015f, 0f, 23f,
          0.043f, 0.143f, 0.617f, 0f, 22f,
          0f, 0f, 0f, 1f, 0f,
      )

  private fun isFilm(bgAssetPath: String?): Boolean =
      bgAssetPath?.endsWith("/widget_film.webp") == true

  private fun drawFilmOver(
      context: Context,
      canvas: Canvas,
      bgAssetPath: String?,
      w: Int,
      h: Int,
      isPixel: Boolean,
  ) {
    if (!isFilm(bgAssetPath)) return
    val over =
        decodeFlutterAsset(
            context, "assets/images/widgetbackground/widget_film_over.webp") ?: return
    canvas.drawBitmap(over, null, Rect(0, 0, w, h), Paint().apply { isFilterBitmap = !isPixel })
    over.recycle()
  }

  private const val DATE_FONT = "assets/fonts/PressStart2P-Regular.ttf"

  /**
   * Names on a contract background's signature lines. Flutter sends the
   * center (fx, fy) and size as fractions of the card, already shrunk to the
   * line. Same as lib/data/together_signs.dart.
   */
  private fun drawSigns(
      context: Context,
      canvas: Canvas,
      signs: JSONArray?,
      contentW: Float,
      contentH: Float,
      fontAsset: String,
  ) {
    if (signs == null) return
    val custom = if (fontAsset.isBlank()) null else assetTypeface(context, fontAsset)
    for (i in 0 until signs.length()) {
      val obj = signs.optJSONObject(i) ?: continue
      // The name on the classroom's board or the king's banner is today's too (Flutter TogetherSignText.daily).
      val daily = dailyIndex(obj)?.let { obj.optJSONArray("of")?.optJSONObject(it) }
      // The film background's date is today's, whenever Flutter saved it.
      val isDate = obj.optBoolean("date")
      val text =
          if (isDate) SimpleDateFormat("''yy MM dd", Locale.US).format(Date())
          else (daily ?: obj).optString("t")
      if (text.isBlank()) continue
      val dateFace = if (isDate) assetTypeface(context, DATE_FONT) else null
      val size = ((daily ?: obj).optDouble("s", 0.0) * contentW).toFloat()
      if (size <= 0f) continue
      val paint =
          TextPaint().apply {
            color = parseArgb(obj.optString("c"), default = 0xFF6B3A4A.toInt())
            textSize = size
            typeface = dateFace ?: custom ?: pixelTypeface(context)
            textAlign = Paint.Align.CENTER
            isAntiAlias = custom != null && !isDate
            isFilterBitmap = true
          }
      // Flutter's 1.2 line box, centered on fy.
      val fm = paint.fontMetrics
      val line = size * 1.2f
      val top = (obj.optDouble("fy", 0.0) * contentH).toFloat() - line / 2f
      val baseline = top + line * -fm.ascent / (fm.descent - fm.ascent).coerceAtLeast(1f)
      canvas.drawText(text, (obj.optDouble("fx", 0.5) * contentW).toFloat(), baseline, paint)
    }
  }

  /**
   * What people hold (Flutter TogetherHeld) is dealt anew every day: "of" has the
   * pictures, "days" which one each day of the cycle shows. Days are counted
   * from 1970 by the phone's calendar, same as Flutter TogetherPeg.today.
   */
  private fun dailyAsset(obj: JSONObject): String? =
      dailyIndex(obj)?.let { obj.optJSONArray("of")?.optString(it) }?.ifBlank { null }

  private fun dailyIndex(obj: JSONObject): Int? {
    val days = obj.optJSONArray("days") ?: return null
    if (days.length() == 0) return null
    val day = Math.floorMod(LocalDate.now().toEpochDay(), days.length().toLong()).toInt()
    return days.optInt(day)
  }

  /** Whether the card shows something else tomorrow without the app. */
  fun changesDaily(bubbles: JSONArray, signs: JSONArray): Boolean =
      signs.optJSONObject(0)?.let { it.optBoolean("date") || it.has("days") } == true ||
          (0 until bubbles.length()).any { bubbles.optJSONObject(it)?.has("days") == true }

  /**
   * Speech bubbles on top of the characters. Each entry: t (text), x/y
   * (center offset from the card center in dp, y up), d ("l"/"r" tail side).
   */
  private fun drawBubbles(
      context: Context,
      canvas: Canvas,
      bubbles: JSONArray?,
      widthPx: Float,
      heightPx: Float,
      density: Float,
      isPixel: Boolean,
      fontAsset: String = "",
      textColorArgb: Int = BUBBLE_INK,
  ) {
    if (bubbles == null || bubbles.length() == 0) return
    // Room font picked in the app, same as the cheer label (buildLabelBitmap).
    // "Basic" (no font asset) is Galmuri, as in Flutter TogetherBubbleLayout.style;
    // Typeface.DEFAULT was the phone's system font and did not match the preview.
    // Anti-aliased so the glyphs stay smooth rather than pixelated.
    // Glyph color follows the decorate text-color picker.
    val custom = if (fontAsset.isBlank()) null else assetTypeface(context, fontAsset)
    val glyphColor = if (textColorArgb == 0) BUBBLE_INK else textColorArgb
    val textPaint =
        TextPaint().apply {
          color = glyphColor
          textSize = BUBBLE_FONT_DP * density
          typeface = custom ?: pixelTypeface(context)
          isAntiAlias = true
          // Smooth emoji (bitmap glyphs) instead of jagged ones.
          isFilterBitmap = true
        }
    val metrics = textPaint.fontMetrics
    val fontHeight = metrics.descent - metrics.ascent
    val lineH = BUBBLE_FONT_DP * BUBBLE_LINE_HEIGHT * density
    val stroke = BUBBLE_BORDER_DP * density
    val fill = Paint().apply {
      color = Color.WHITE
      isAntiAlias = true
    }
    val outline =
        Paint().apply {
          color = BUBBLE_INK
          style = Paint.Style.STROKE
          strokeWidth = stroke
          strokeJoin = Paint.Join.ROUND
          isAntiAlias = true
        }
    val stickerBitmaps = HashMap<String, Bitmap?>()
    for (i in 0 until bubbles.length()) {
      val obj = bubbles.optJSONObject(i) ?: continue
      // Sticker (Flutter TogetherSticker): the picture as is in a kw x kh dp
      // box, centered on x/y, grown by s and turned by r like a bubble.
      val stickerAsset = dailyAsset(obj) ?: obj.optString("k")
      if (stickerAsset.isNotBlank()) {
        val bmp =
            stickerBitmaps.getOrPut(stickerAsset) { decodeFlutterAsset(context, stickerAsset) }
        val kw = obj.optDouble("kw", 0.0).toFloat() * density
        val kh = obj.optDouble("kh", 0.0).toFloat() * density
        if (bmp == null || kw <= 0f || kh <= 0f) continue
        // The lunch table (Flutter TogetherLunch) covers the card exactly
        // like the background under it.
        if (obj.optBoolean("full")) {
          canvas.drawBitmap(
              bmp,
              null,
              RectF(0f, 0f, widthPx, heightPx),
              Paint().apply {
                isFilterBitmap = !isPixel
                isAntiAlias = !isPixel
              },
          )
          continue
        }
        // Clothes pegs (Flutter TogetherPegs) come at fractions of a dp.
        val cx = widthPx / 2f + obj.optDouble("x", 0.0).toFloat() * density
        val cy = heightPx / 2f - obj.optDouble("y", 0.0).toFloat() * density
        val degrees = ((obj.optInt("r", 0) % 360) + 360) % 360
        val grow = obj.optInt("s", 100).coerceIn(50, 300) / 100f
        canvas.save()
        if (degrees != 0) canvas.rotate(degrees.toFloat(), cx, cy)
        canvas.scale(grow, grow, cx, cy)
        val paint =
            Paint().apply {
              isFilterBitmap = !isPixel
              isAntiAlias = !isPixel
            }
        canvas.drawBitmap(
            bmp, null, RectF(cx - kw / 2f, cy - kh / 2f, cx + kw / 2f, cy + kh / 2f), paint)
        canvas.restore()
        continue
      }
      val text = obj.optString("t").trim()
      // Each bubble's own text color (resolved in Dart); older data has none.
      textPaint.color =
          obj.optString("c").takeIf { it.isNotBlank() }?.let {
            runCatching { Color.parseColor(it) }.getOrNull()
          } ?: glyphColor
      // A blank bubble is sized from one space, like TogetherBubbleLayout.size.
      val boxW = textPaint.measureText(text.ifEmpty { " " }) + BUBBLE_PAD_X_DP * 2f * density
      val boxH = lineH + (BUBBLE_PAD_Y_DP * 2f + BUBBLE_TAIL_H_DP) * density
      val left = widthPx / 2f + obj.optInt("x", 0) * density - boxW / 2f
      val top = heightPx / 2f - obj.optInt("y", 0) * density - boxH / 2f
      val tailLeft = obj.optString("d") != "r"
      val degrees = ((obj.optInt("r", 0) % 360) + 360) % 360
      canvas.save()
      if (degrees != 0) {
        canvas.rotate(degrees.toFloat(), left + boxW / 2f, top + boxH / 2f)
      }
      // Grows from the center, the point x/y describe.
      val scale = obj.optInt("s", 100).coerceIn(50, 300) / 100f
      canvas.scale(scale, scale, left + boxW / 2f, top + boxH / 2f)
      // Stroke stays inside the box so the tail tip is not cut.
      canvas.translate(left + stroke / 2f, top + stroke / 2f)
      val path = bubblePath(boxW - stroke, boxH - stroke, tailLeft, density)
      canvas.drawPath(path, fill)
      canvas.drawPath(path, outline)
      // Flutter centers the glyphs in a line box of fontSize × 1.2.
      val baseline =
          BUBBLE_PAD_Y_DP * density - stroke / 2f + (lineH - fontHeight) / 2f - metrics.ascent
      canvas.drawText(text, BUBBLE_PAD_X_DP * density - stroke / 2f, baseline, textPaint)
      canvas.restore()
    }
  }

  /** Smooth rounded body + triangle tail, matching Flutter _BubblePainter.outline. */
  private fun bubblePath(w: Float, h: Float, tailLeft: Boolean, density: Float): Path {
    val tailH = BUBBLE_TAIL_H_DP * density
    val tailW = BUBBLE_TAIL_W_DP * density
    val inset = BUBBLE_TAIL_INSET_DP * density
    val corner = BUBBLE_CORNER_DP * density
    val bodyH = h - tailH
    val path =
        Path().apply {
          addRoundRect(RectF(0f, 0f, w, bodyH), corner, corner, Path.Direction.CW)
        }
    val base = if (tailLeft) inset else w - inset - tailW
    val tipX = base + tailW / 2f
    val tipY = h
    val tail =
        Path().apply {
          moveTo(base, bodyH - 1f)
          lineTo(tipX, tipY)
          lineTo(base + tailW, bodyH - 1f)
          close()
        }
    path.op(tail, Path.Op.UNION)
    return path
  }

  /** Cheer text as bitmap so pixel (Galmuri) / clean fonts both work in RemoteViews. */
  fun buildLabelBitmap(
      context: Context,
      text: String,
      textScale: Int,
      isPixel: Boolean,
      maxWidthPx: Int,
      maxHeightPx: Int,
      textColorArgb: Int = 0xFFF26B8A.toInt(),
      fontAsset: String = "",
      pixelsPerDp: Float = 0f,
  ): Bitmap {
    val density =
        if (pixelsPerDp > 0f) pixelsPerDp else context.resources.displayMetrics.density
    val maxWidth = maxWidthPx.coerceAtLeast(32)
    val maxHeight = maxHeightPx.coerceAtLeast(1)
    // Decorate font picked in the app. Same size/weight as TogetherCheerLayout.style.
    val custom = if (fontAsset.isBlank()) null else assetTypeface(context, fontAsset)
    val pixel = isPixel && custom == null
    val baseSp = if (pixel) 16f else 22f
    val textSizePx = baseSp * (textScale / 100f) * density
    val face =
        custom
            ?: if (isPixel) pixelTypeface(context)
            else Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    val paint =
        TextPaint().apply {
          color = textColorArgb
          this.textSize = textSizePx
          typeface = face
          isAntiAlias = !pixel
          // Emoji are bitmap glyphs: filtered they stay smooth, while the
          // pixel font (outline glyphs, no anti-aliasing) stays crisp.
          isFilterBitmap = true
          // Galmuri has no bold face. Faux bold widens glyphs and wraps earlier than Flutter.
          isFakeBoldText = false
          if (!pixel && custom == null) letterSpacing = -0.1f / textSizePx
        }
    val fontHeight = (paint.fontMetrics.descent - paint.fontMetrics.ascent).coerceAtLeast(1f)
    val spacingAdd = textSizePx * 1.2f - fontHeight
    // Newlines come from the Flutter preview. Do not wrap those lines again.
    // StaticLayout.width is the constraint (16384), not the ink width — scale by the lines.
    val layout =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, 16384)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setLineSpacing(spacingAdd, 1f)
            .setIncludePad(false)
            .build()
    var textWidth = 1f
    for (i in 0 until layout.lineCount) {
      textWidth = max(textWidth, layout.getLineWidth(i))
    }
    val scaleH = if (layout.height > maxHeight) maxHeight.toFloat() / layout.height else 1f
    val scaleW = if (textWidth > maxWidth) maxWidth / textWidth else 1f
    val scale = min(scaleH, scaleW)
    val width = (textWidth * scale).roundToInt().coerceAtLeast(1)
    val height = (layout.height * scale).roundToInt().coerceAtLeast(1)
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    // Center alignment sits in the 16384px layout, not at x=0. Shift the ink into the bitmap.
    val inkLeft = (layout.width - textWidth) / 2f
    canvas.translate(-inkLeft * scale, 0f)
    canvas.scale(scale, scale)
    layout.draw(canvas)
    return bitmap
  }

  /**
   * RemoteViews parcels fail once a bitmap is about 1MB.
   * ImageViews scale the result back up, so a smaller bitmap still fills the widget.
   */
  fun fitBitmap(source: Bitmap, maxEdge: Int): Bitmap {
    val longest = max(source.width, source.height)
    if (longest <= maxEdge) return source
    val scale = maxEdge.toFloat() / longest
    val w = (source.width * scale).roundToInt().coerceAtLeast(1)
    val h = (source.height * scale).roundToInt().coerceAtLeast(1)
    val scaled = Bitmap.createScaledBitmap(source, w, h, true)
    if (scaled != source) source.recycle()
    return scaled
  }

  /** Character art; nearest-neighbor when pixel so sprites stay crisp. */
  fun characterBitmap(
      context: Context,
      characterId: String,
      widthDp: Int,
      heightDp: Int,
      isPixel: Boolean,
      pixelsPerDp: Float = 0f,
      assetPath: String = "",
  ): Bitmap {
    val scale = if (pixelsPerDp > 0f) pixelsPerDp else context.resources.displayMetrics.density
    val w = (widthDp * scale).roundToInt().coerceAtLeast(8)
    val h = (heightDp * scale).roundToInt().coerceAtLeast(8)
    val resId = drawableFor(characterId)
    val src =
        (if (assetPath.isNotBlank()) decodeFlutterAsset(context, assetPath) else null)
            ?: myCharacterFile(context, characterId)?.let { decodeFlutterAsset(context, it) }
            ?: decodeFlutterAsset(context, assetFor(characterId))
            ?: BitmapFactory.decodeResource(context.resources, resId)
            ?: run {
              val drawable =
                  ResourcesCompat.getDrawable(context.resources, resId, null)
              val bw = drawable?.intrinsicWidth?.coerceAtLeast(1) ?: w
              val bh = drawable?.intrinsicHeight?.coerceAtLeast(1) ?: h
              val bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
              val canvas = Canvas(bmp)
              drawable?.setBounds(0, 0, bw, bh)
              drawable?.draw(canvas)
              bmp
            }
    val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(out)
    val paint =
        Paint().apply {
          isFilterBitmap = !isPixel
          isAntiAlias = !isPixel
        }
    // BoxFit.contain — same as Flutter Image.asset fit.
    val fit = min(w.toFloat() / src.width, h.toFloat() / src.height)
    // Enlarging past the PNG with nearest-neighbor is what looks broken on Galaxy.
    if (fit > 1f) {
      paint.isFilterBitmap = true
      paint.isAntiAlias = true
    }
    val dw = (src.width * fit).toInt().coerceAtLeast(1)
    val dh = (src.height * fit).toInt().coerceAtLeast(1)
    val left = (w - dw) / 2
    val top = (h - dh) / 2
    canvas.drawBitmap(src, null, Rect(left, top, left + dw, top + dh), paint)
    if (src != out) src.recycle()
    return out
  }

  @Volatile private var cachedPixelTypeface: Typeface? = null
  private val assetTypefaces = java.util.concurrent.ConcurrentHashMap<String, Typeface>()

  /** Font bundled by Flutter (pubspec `fonts:`), e.g. `assets/fonts/Jua-Regular.ttf`. */
  private fun assetTypeface(context: Context, asset: String): Typeface? {
    assetTypefaces[asset]?.let { return it }
    return try {
      Typeface.createFromAsset(context.assets, "flutter_assets/$asset").also {
        assetTypefaces[asset] = it
      }
    } catch (e: Exception) {
      android.util.Log.e("DdayWidget", "Widget font missing: $asset", e)
      null
    }
  }

  private fun pixelTypeface(context: Context): Typeface {
    cachedPixelTypeface?.let { return it }
    val assetPaths =
        listOf(
            "fonts/Galmuri11.ttf",
            "flutter_assets/assets/fonts/Galmuri11.ttf",
            "fonts/PressStart2P-Regular.ttf",
            "flutter_assets/assets/fonts/PressStart2P-Regular.ttf",
        )
    for (path in assetPaths) {
      try {
        val face = Typeface.createFromAsset(context.assets, path)
        cachedPixelTypeface = face
        return face
      } catch (_: Exception) {
        // try next
      }
    }
    try {
      ResourcesCompat.getFont(context, R.font.galmuri11)?.let {
        cachedPixelTypeface = it
        return it
      }
    } catch (_: Exception) {
      // ignore
    }
    try {
      ResourcesCompat.getFont(context, R.font.press_start_2p)?.let {
        cachedPixelTypeface = it
        return it
      }
    } catch (_: Exception) {
      // ignore
    }
    android.util.Log.e("DdayWidget", "Pixel font missing; widget text will look non-pixel")
    return Typeface.DEFAULT
  }

  /** Gallery photos are absolute files. Bundled themes stay in assets. */
  private fun isPhotoFile(assetPath: String?): Boolean {
    if (assetPath.isNullOrBlank()) return false
    return assetPath.startsWith("/") || assetPath.startsWith("file://")
  }

  /** Fill [dest] without stretching. Extra edges are cropped. */
  private fun drawCover(canvas: Canvas, bitmap: Bitmap, dest: Rect, paint: Paint) {
    val srcW = bitmap.width.toFloat()
    val srcH = bitmap.height.toFloat()
    if (srcW <= 0f || srcH <= 0f) return
    val dstW = dest.width().toFloat()
    val dstH = dest.height().toFloat()
    val scale = max(dstW / srcW, dstH / srcH)
    val cropW = dstW / scale
    val cropH = dstH / scale
    val left = ((srcW - cropW) / 2f).roundToInt().coerceAtLeast(0)
    val top = ((srcH - cropH) / 2f).roundToInt().coerceAtLeast(0)
    val right = (left + cropW.roundToInt()).coerceAtMost(bitmap.width)
    val bottom = (top + cropH.roundToInt()).coerceAtMost(bitmap.height)
    if (right <= left || bottom <= top) {
      canvas.drawBitmap(bitmap, null, dest, paint)
      return
    }
    canvas.drawBitmap(bitmap, Rect(left, top, right, bottom), dest, paint)
  }

  /** Downsample and honor camera rotation so a gallery photo stays intact. */
  private fun decodePhotoFile(filePath: String): Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(filePath, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    val maxEdge = 1600
    var sample = 1
    while (bounds.outWidth / sample > maxEdge || bounds.outHeight / sample > maxEdge) {
      sample *= 2
    }
    val decoded =
        BitmapFactory.decodeFile(
            filePath,
            BitmapFactory.Options().apply { inSampleSize = sample },
        ) ?: return null
    val orientation =
        try {
          ExifInterface(filePath).getAttributeInt(
              ExifInterface.TAG_ORIENTATION,
              ExifInterface.ORIENTATION_NORMAL,
          )
        } catch (_: Exception) {
          ExifInterface.ORIENTATION_NORMAL
        }
    val matrix = Matrix()
    when (orientation) {
      ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
      ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
      ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
      ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
      ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
      ExifInterface.ORIENTATION_TRANSPOSE -> {
        matrix.postRotate(90f)
        matrix.preScale(-1f, 1f)
      }
      ExifInterface.ORIENTATION_TRANSVERSE -> {
        matrix.postRotate(270f)
        matrix.preScale(-1f, 1f)
      }
      else -> return decoded
    }
    val rotated =
        Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
    if (rotated != decoded) decoded.recycle()
    return rotated
  }

  /** Load a Flutter asset (e.g. assets/images/…) from the APK AssetManager. */
  fun decodeFlutterAsset(context: Context, assetPath: String?): Bitmap? {
    if (assetPath.isNullOrBlank()) return null
    // Backgrounds became WebP. A widget placed before that update still has
    // the old name saved until the app is opened again.
    if (assetPath.startsWith("assets/images/widgetbackground/") && assetPath.endsWith(".png")) {
      return decodeFlutterAsset(context, assetPath.removeSuffix(".png") + ".webp")
    }
    val filePath = when {
      assetPath.startsWith("file://") -> assetPath.removePrefix("file://")
      assetPath.startsWith("/") -> assetPath
      else -> null
    }
    if (filePath != null) {
      return try {
        decodePhotoFile(filePath)
      } catch (_: Throwable) {
        null
      }
    }
    // Flutter stores spaces in asset file names as %20 inside the APK.
    val encoded = assetPath.replace(" ", "%20")
    val candidates =
        listOf(
            "flutter_assets/$encoded",
            "flutter_assets/$assetPath",
            encoded,
            assetPath,
            assetPath.removePrefix("assets/").let { "flutter_assets/assets/$it" },
            encoded.removePrefix("assets/").let { "flutter_assets/assets/$it" },
        )
    for (path in candidates) {
      try {
        context.assets.open(path).use { stream ->
          return BitmapFactory.decodeStream(stream)
        }
      } catch (_: Exception) {
        // try next
      }
    }
    return null
  }

  fun parseArgb(hex: String?, default: Int = 0xFFFFF3E8.toInt()): Int {
    if (hex.isNullOrBlank()) return default
    return try {
      val cleaned = hex.trim().removePrefix("#")
      val value = cleaned.toLong(16)
      when (cleaned.length) {
        6 -> (0xFF000000 or value).toInt()
        8 -> value.toInt()
        else -> default
      }
    } catch (_: Exception) {
      default
    }
  }

  /**
   * Slightly darker tone of the fill — matches Flutter
   * [TogetherWidgetPreview.borderColorForBg] (HSL, not HSV).
   */
  fun borderColorForBg(bgArgb: Int): Int {
    val r = Color.red(bgArgb) / 255f
    val g = Color.green(bgArgb) / 255f
    val b = Color.blue(bgArgb) / 255f
    val (h, s, l) = rgbToHsl(r, g, b)
    val newL = (l * 0.78f).coerceIn(0.15f, 0.92f)
    val newS = (s * 1.05f).coerceIn(0f, 1f)
    val (nr, ng, nb) = hslToRgb(h, newS, newL)
    return Color.argb(
        Color.alpha(bgArgb),
        (nr * 255f + 0.5f).toInt().coerceIn(0, 255),
        (ng * 255f + 0.5f).toInt().coerceIn(0, 255),
        (nb * 255f + 0.5f).toInt().coerceIn(0, 255),
    )
  }

  private fun rgbToHsl(r: Float, g: Float, b: Float): FloatArray {
    val maxC = max(r, max(g, b))
    val minC = min(r, min(g, b))
    val l = (maxC + minC) / 2f
    if (maxC == minC) return floatArrayOf(0f, 0f, l)
    val d = maxC - minC
    val s = if (l > 0.5f) d / (2f - maxC - minC) else d / (maxC + minC)
    val h =
        when (maxC) {
          r -> ((g - b) / d + if (g < b) 6f else 0f) / 6f
          g -> ((b - r) / d + 2f) / 6f
          else -> ((r - g) / d + 4f) / 6f
        }
    return floatArrayOf(h, s, l)
  }

  private fun hslToRgb(h: Float, s: Float, l: Float): FloatArray {
    if (s == 0f) return floatArrayOf(l, l, l)
    val q = if (l < 0.5f) l * (1f + s) else l + s - l * s
    val p = 2f * l - q
    return floatArrayOf(
        hueToRgb(p, q, h + 1f / 3f),
        hueToRgb(p, q, h),
        hueToRgb(p, q, h - 1f / 3f),
    )
  }

  private fun hueToRgb(p: Float, q: Float, tIn: Float): Float {
    var t = tIn
    if (t < 0f) t += 1f
    if (t > 1f) t -= 1f
    return when {
      t < 1f / 6f -> p + (q - p) * 6f * t
      t < 1f / 2f -> q
      t < 2f / 3f -> p + (q - p) * (2f / 3f - t) * 6f
      else -> p
    }
  }

  fun buildPixelHeartBitmap(context: Context, sizeDp: Int = 16): Bitmap {
    val rows =
        arrayOf(
            "................",
            "...RRR....RRR...",
            "..RRRRR..RRRRR..",
            ".RRRRRRRRRRRRRR.",
            ".RRRRRRRRRRRRRR.",
            "..RRRRRRRRRRRR..",
            "...RRRRRRRRRR...",
            "....RRRRRRRR....",
            ".....RRRRRR.....",
            "......RRRR......",
            ".......RR.......",
            "................",
            "................",
            "................",
            "................",
            "................",
        )
    val size = dp(context, sizeDp).coerceAtLeast(12)
    val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val cell = size / 16f
    val paint = Paint().apply {
      style = Paint.Style.FILL
      isAntiAlias = false
      isFilterBitmap = false
    }
    val color = 0xFFE85A7A.toInt()
    for (y in rows.indices) {
      val row = rows[y]
      for (x in row.indices) {
        if (row[x] != 'R') continue
        paint.color = color
        canvas.drawRect(x * cell, y * cell, (x + 1) * cell + 0.3f, (y + 1) * cell + 0.3f, paint)
      }
    }
    return bitmap
  }

  fun buildCleanHeartBitmap(context: Context, sizeDp: Int = 14): Bitmap {
    val size = dp(context, sizeDp).coerceAtLeast(12)
    val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val paint =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
          color = 0xFFF5A0B8.toInt()
          style = Paint.Style.FILL
        }
    val w = size.toFloat()
    val h = size.toFloat()
    val path =
        Path().apply {
          moveTo(w * 0.5f, h * 0.82f)
          cubicTo(w * 0.12f, h * 0.58f, w * 0.05f, h * 0.28f, w * 0.32f, h * 0.18f)
          cubicTo(w * 0.42f, h * 0.12f, w * 0.5f, h * 0.22f, w * 0.5f, h * 0.32f)
          cubicTo(w * 0.5f, h * 0.22f, w * 0.58f, h * 0.12f, w * 0.68f, h * 0.18f)
          cubicTo(w * 0.95f, h * 0.28f, w * 0.88f, h * 0.58f, w * 0.5f, h * 0.82f)
          close()
        }
    canvas.drawPath(path, paint)
    return bitmap
  }

  /**
   * Soft mosaic: equal-size square pixels, subtle shade noise (not a checker).
   */
  private fun drawPixelMosaicRoundRect(
      canvas: Canvas,
      rect: RectF,
      cornerPx: Float,
      fillArgb: Int,
      density: Float,
  ) {
    val path =
        Path().apply {
          addRoundRect(rect, cornerPx, cornerPx, Path.Direction.CW)
        }
    canvas.save()
    canvas.clipPath(path)

    val a = (fillArgb ushr 24) and 0xFF
    val r = (fillArgb ushr 16) and 0xFF
    val g = (fillArgb ushr 8) and 0xFF
    val b = fillArgb and 0xFF
    fun mix(t: Float, toward: Int): Int {
      val tr = (toward ushr 16) and 0xFF
      val tg = (toward ushr 8) and 0xFF
      val tb = toward and 0xFF
      val nr = (r + (tr - r) * t).toInt().coerceIn(0, 255)
      val ng = (g + (tg - g) * t).toInt().coerceIn(0, 255)
      val nb = (b + (tb - b) * t).toInt().coerceIn(0, 255)
      return (a shl 24) or (nr shl 16) or (ng shl 8) or nb
    }
    val shades =
        intArrayOf(
            mix(0.14f, 0xFFFFFFFF.toInt()),
            mix(0.07f, 0xFFFFFFFF.toInt()),
            fillArgb,
            mix(0.10f, 0xFFE8D98A.toInt()),
            mix(0.035f, 0xFF000000.toInt()),
            mix(0.06f, 0xFF000000.toInt()),
        )

    val w = rect.width()
    val h = rect.height()
    var seed =
        (fillArgb xor w.toInt() xor (h.toInt() shl 8)).let { if (it == 0) 0xA5A5 else it }
    fun next(): Float {
      seed = (1103515245 * seed + 12345) and 0x7fffffff
      return seed / 2147483647f
    }

    val unit = (8f * density).coerceIn(4f, 18f)
    val cols = kotlin.math.ceil(w / unit).toInt()
    val rows = kotlin.math.ceil(h / unit).toInt()
    val paint = Paint().apply { isAntiAlias = false }

    for (row in 0 until rows) {
      for (col in 0 until cols) {
        val n = next()
        val idx =
            when {
              n < 0.22f -> 0
              n < 0.42f -> 1
              n < 0.62f -> 2
              n < 0.80f -> 3
              n < 0.92f -> 4
              else -> 5
            }
        paint.color = shades[idx]
        val x = rect.left + col * unit
        val y = rect.top + row * unit
        canvas.drawRect(x, y, x + unit + 0.4f, y + unit + 0.4f, paint)
      }
    }
    canvas.restore()
  }

  private fun dp(context: Context, value: Int): Int {
    return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            context.resources.displayMetrics,
        )
        .toInt()
  }
}
