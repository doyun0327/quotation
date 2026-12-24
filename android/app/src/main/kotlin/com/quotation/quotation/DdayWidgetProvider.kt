package com.quotation.quotation

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileOutputStream
import java.util.Calendar
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToInt
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject

/** Legacy / fallback receiver (2×2). Prefer size-specific subclasses when pinning. */
open class DdayWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    appWidgetIds.forEach { widgetId ->
      updateOne(context, appWidgetManager, widgetId, widgetData)
    }
  }

  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle,
  ) {
    super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    onUpdate(context, appWidgetManager, intArrayOf(appWidgetId))
  }

  override fun onReceive(context: Context, intent: Intent) {
    val action = intent.action
    if (action == Intent.ACTION_BOOT_COMPLETED ||
        action == Intent.ACTION_MY_PACKAGE_REPLACED ||
        action == ACTION_NEW_DAY) {
      val manager = AppWidgetManager.getInstance(context)
      val ids = manager.getAppWidgetIds(ComponentName(context, javaClass))
      if (ids.isNotEmpty()) onUpdate(context, manager, ids)
    }
    super.onReceive(context, intent)
  }

  override fun onDeleted(context: Context, appWidgetIds: IntArray) {
    super.onDeleted(context, appWidgetIds)
    val prefs = HomeWidgetPlugin.getData(context)
    // Both copies: the flutter.* one is merged back in on every read, so
    // clearing only the plain key let a removed widget keep its room.
    val bindings = mergedBindings(prefs)
    for (id in appWidgetIds) {
      bindings.remove(id.toString())
      deleteTogetherImages(context, id)
    }
    writeBindings(prefs, bindings).apply()
  }

  /**
   * Redraws just after midnight, for the date on the film background and
   * the day's weights at the gym. Not exact and does not wake the phone: a
   * sleeping screen shows neither.
   */
  private fun scheduleNewDay(context: Context) {
    val alarms = context.getSystemService(AlarmManager::class.java) ?: return
    val at =
        Calendar.getInstance().apply {
          add(Calendar.DAY_OF_YEAR, 1)
          set(Calendar.HOUR_OF_DAY, 0)
          set(Calendar.MINUTE, 0)
          set(Calendar.SECOND, 1)
          set(Calendar.MILLISECOND, 0)
        }
    val pending =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, javaClass).setAction(ACTION_NEW_DAY),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    alarms.set(AlarmManager.RTC, at.timeInMillis, pending)
  }

  private fun updateOne(
      context: Context,
      appWidgetManager: AppWidgetManager,
      widgetId: Int,
      widgetData: SharedPreferences,
  ) {
    try {
      drawOne(context, appWidgetManager, widgetId, widgetData)
    } catch (e: Exception) {
      Log.e(TAG, "together widget update failed id=$widgetId", e)
    }
  }

  private fun drawOne(
      context: Context,
      appWidgetManager: AppWidgetManager,
      widgetId: Int,
      widgetData: SharedPreferences,
  ) {
    val shape = readShape(widgetData)
    val sizeId = readSize(widgetData)
    // Lay out on the shared design card (same dp as Flutter homeSize and the
    // iPhone card). ImageView fitCenter scales it to the launcher cell, so
    // characters/text keep the same proportions and clipping as on iPhone;
    // leftover cell space stays transparent.
    val (canvasW, canvasH) = DdayWidgetVisuals.designCardDp(sizeId)
    val cornerDp = DdayWidgetVisuals.DESIGN_CORNER_DP

    val roomId = bindRoom(widgetData, widgetId)
    if (roomId.isBlank()) return
    // A room I left: say so and ask for the widget to be removed, instead of
    // drawing it with another room's leftovers.
    if (readLeftRoomIds(widgetData).contains(roomId)) {
      drawLeftRoom(context, appWidgetManager, widgetId, widgetData, canvasW, canvasH)
      return
    }
    val room = readJson(widgetData, "ddayRoomsJson").optJSONObject(roomId)
    val label = roomStr(room, "label", readString(widgetData, "ddayLabel"))
    val meId = roomStr(room, "me", readString(widgetData, "ddayCharMe")).ifBlank { "basic" }
    val friendId = roomStr(room, "friend", readString(widgetData, "ddayCharFriend"))
    val chars = room?.optJSONArray("chars") ?: JSONArray()
    val bubbles = room?.optJSONArray("bubbles") ?: JSONArray()
    val signs = room?.optJSONArray("signs") ?: JSONArray()
    val style = readString(widgetData, "visualStyle").ifBlank { "pixel" }
    val meOffsetX = roomInt(room, "meX", readInt(widgetData, "ddayMeOffsetX", 0))
    val meOffsetY = roomInt(room, "meY", readInt(widgetData, "ddayMeOffsetY", 0))
    val friendOffsetX = roomInt(room, "friendX", readInt(widgetData, "ddayFriendOffsetX", 0))
    val friendOffsetY = roomInt(room, "friendY", readInt(widgetData, "ddayFriendOffsetY", 0))
    val textOffsetX = roomInt(room, "textX", readInt(widgetData, "ddayTextOffsetX", 0))
    val textOffsetY = roomInt(room, "textY", readInt(widgetData, "ddayTextOffsetY", 0))
    val textRotation = roomInt(room, "textRotation", 0)
    val textFontAsset = roomStr(room, "textFont", "")
    val charScale = roomInt(room, "charScale", readInt(widgetData, "ddayCharScale", 100)).coerceIn(20, 300)
    val friendScale =
        roomInt(room, "friendScale", readInt(widgetData, "ddayFriendCharScale", charScale))
            .coerceIn(20, 300)
    val textScale =
        roomInt(room, "textScale", readInt(widgetData, "ddayTextScale", 100)).coerceIn(20, 240)
    val bgAsset = roomStr(room, "bgAsset", readString(widgetData, "ddayBgAsset"))
    val textColor =
        DdayWidgetVisuals.parseArgb(
            roomStr(room, "textColor", readString(widgetData, "ddayTextColor")).ifBlank { null },
            default = 0xFFF26B8A.toInt(),
        )
    val isPixel = style != "clean"
    if (DdayWidgetVisuals.changesDaily(bubbles, signs)) scheduleNewDay(context)

    val composite =
        DdayWidgetVisuals.buildTogetherWidgetBitmap(
            context = context,
            shape = shape,
            widthDp = canvasW,
            heightDp = canvasH,
            bgAssetPath = bgAsset.ifBlank { null },
            textColorArgb = textColor,
            isPixel = isPixel,
            label = label,
            textScale = textScale,
            textOffsetX = textOffsetX,
            textOffsetY = textOffsetY,
            textRotation = textRotation,
            textFontAsset = textFontAsset,
            meId = meId,
            friendId = friendId,
            meOffsetX = meOffsetX,
            meOffsetY = meOffsetY,
            friendOffsetX = friendOffsetX,
            friendOffsetY = friendOffsetY,
            charScale = charScale,
            friendScale = friendScale,
            sizeCharFactor = DdayWidgetVisuals.charFactor(sizeId),
            chars = chars,
            bubbles = bubbles,
            signs = signs,
            pixelsPerDp = DdayWidgetVisuals.WIDGET_PIXELS_PER_DP,
        )

    val imageUri =
        try {
          publishTogetherImage(context, widgetId, composite)
        } catch (e: Exception) {
          Log.e(TAG, "together widget image file failed id=$widgetId", e)
          null
        }

    val views =
        RemoteViews(context.packageName, R.layout.dday_widget).apply {
          val launchUri =
              Uri.parse("dearly://together").buildUpon().apply {
                if (roomId.isNotBlank()) appendQueryParameter("room", roomId)
              }.build()
          val launchIntent =
              HomeWidgetLaunchIntent.getActivity(
                  context,
                  MainActivity::class.java,
                  launchUri,
              )
          setOnClickPendingIntent(R.id.dday_widget_root, launchIntent)
          setOnClickPendingIntent(R.id.dday_composite, launchIntent)
          if (imageUri != null) {
            setImageViewUri(R.id.dday_composite, imageUri)
          } else {
            setImageViewBitmap(
                R.id.dday_composite,
                DdayWidgetVisuals.fitBitmap(composite, 480),
            )
          }
        }
    if (imageUri != null) composite.recycle()

    // Let Flutter decorate preview use the same dp + corner as this host.
    val hosts = readJson(widgetData, "ddayHostByRoom")
    if (roomId.isNotBlank()) {
      hosts.put(
          roomId,
          JSONObject()
              .put("w", canvasW.toString())
              .put("h", canvasH.toString())
              .put("corner", cornerDp)
              .put("sizeId", sizeId),
      )
    }
    widgetData
        .edit()
        .putInt("ddayHostWidthDp", canvasW.roundToInt())
        .putInt("ddayHostHeightDp", canvasH.roundToInt())
        .putString("ddayHostWidthExact", canvasW.toString())
        .putString("ddayHostHeightExact", canvasH.toString())
        .putString("ddayHostSizeId", sizeId)
        .putInt("ddayHostCornerDp", cornerDp)
        .putInt("flutter.ddayHostWidthDp", canvasW.roundToInt())
        .putInt("flutter.ddayHostHeightDp", canvasH.roundToInt())
        .putString("flutter.ddayHostWidthExact", canvasW.toString())
        .putString("flutter.ddayHostHeightExact", canvasH.toString())
        .putString("flutter.ddayHostSizeId", sizeId)
        .putInt("flutter.ddayHostCornerDp", cornerDp)
        .putString("ddayHostByRoom", hosts.toString())
        .apply()

    appWidgetManager.updateAppWidget(widgetId, views)
  }

  /**
   * Preview shown in the system "add to home screen" sheet.
   * Uses the room the app just saved, so the sheet matches the decorated widget.
   */
  fun buildPinPreview(context: Context, sizeId: String): RemoteViews {
    val prefs = HomeWidgetPlugin.getData(context)
    val normalized = normalizeSize(sizeId)
    val pending = readString(prefs, "ddayPendingRoomId")
    val roomId = if (pending.isNotBlank()) pending else readString(prefs, "ddayRoomId")
    val room = readJson(prefs, "ddayRoomsJson").optJSONObject(roomId)
    val label = roomStr(room, "label", readString(prefs, "ddayLabel"))
    val meId = roomStr(room, "me", readString(prefs, "ddayCharMe")).ifBlank { "basic" }
    val friendId = roomStr(room, "friend", readString(prefs, "ddayCharFriend"))
    val chars = room?.optJSONArray("chars") ?: JSONArray()
    val bubbles = room?.optJSONArray("bubbles") ?: JSONArray()
    val signs = room?.optJSONArray("signs") ?: JSONArray()
    val style = readString(prefs, "visualStyle").ifBlank { "pixel" }
    val meOffsetX = roomInt(room, "meX", readInt(prefs, "ddayMeOffsetX", 0))
    val meOffsetY = roomInt(room, "meY", readInt(prefs, "ddayMeOffsetY", 0))
    val friendOffsetX = roomInt(room, "friendX", readInt(prefs, "ddayFriendOffsetX", 0))
    val friendOffsetY = roomInt(room, "friendY", readInt(prefs, "ddayFriendOffsetY", 0))
    val textOffsetX = roomInt(room, "textX", readInt(prefs, "ddayTextOffsetX", 0))
    val textOffsetY = roomInt(room, "textY", readInt(prefs, "ddayTextOffsetY", 0))
    val textRotation = roomInt(room, "textRotation", 0)
    val textFontAsset = roomStr(room, "textFont", "")
    val charScale = roomInt(room, "charScale", readInt(prefs, "ddayCharScale", 100)).coerceIn(20, 300)
    val friendScale =
        roomInt(room, "friendScale", readInt(prefs, "ddayFriendCharScale", charScale))
            .coerceIn(20, 300)
    val textScale =
        roomInt(room, "textScale", readInt(prefs, "ddayTextScale", 100)).coerceIn(20, 240)
    val bgAsset = roomStr(room, "bgAsset", readString(prefs, "ddayBgAsset"))
    val textColor =
        DdayWidgetVisuals.parseArgb(
            roomStr(room, "textColor", readString(prefs, "ddayTextColor")).ifBlank { null },
            default = 0xFFF26B8A.toInt(),
        )
    val isPixel = style != "clean"
    val (canvasW, canvasH) = DdayWidgetVisuals.designCardDp(normalized)
    val bitmap =
        DdayWidgetVisuals.buildTogetherWidgetBitmap(
            context = context,
            shape = "square",
            widthDp = canvasW,
            heightDp = canvasH,
            bgAssetPath = bgAsset.ifBlank { null },
            textColorArgb = textColor,
            isPixel = isPixel,
            label = label,
            textScale = textScale,
            textOffsetX = textOffsetX,
            textOffsetY = textOffsetY,
            textRotation = textRotation,
            textFontAsset = textFontAsset,
            meId = meId,
            friendId = friendId,
            meOffsetX = meOffsetX,
            meOffsetY = meOffsetY,
            friendOffsetX = friendOffsetX,
            friendOffsetY = friendOffsetY,
            charScale = charScale,
            friendScale = friendScale,
            sizeCharFactor = DdayWidgetVisuals.charFactor(normalized),
            chars = chars,
            bubbles = bubbles,
            signs = signs,
        )
    val preview = scaleForPinSheet(bitmap, isPixel)
    return wrapPinPreview(context, preview, canvasW, canvasH)
  }

  /** Compact image shown in the system add-widget sheet. */
  fun wrapPinPreview(
      context: Context,
      bitmap: Bitmap,
      widthDp: Float,
      heightDp: Float,
  ): RemoteViews {
    val (viewW, viewH) = pinPreviewPx(context, widthDp, heightDp)
    return RemoteViews(context.packageName, R.layout.dday_widget_pin_prompt).apply {
      setImageViewBitmap(R.id.dday_pin_preview, bitmap)
      setInt(R.id.dday_pin_preview, "setMinimumWidth", viewW)
      setInt(R.id.dday_pin_preview, "setMinimumHeight", viewH)
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        setViewLayoutWidth(R.id.dday_pin_preview, viewW.toFloat(), TypedValue.COMPLEX_UNIT_PX)
        setViewLayoutHeight(R.id.dday_pin_preview, viewH.toFloat(), TypedValue.COMPLEX_UNIT_PX)
      }
    }
  }

  /** Widget aspect, shrunk so the pin sheet stays short. */
  private fun pinPreviewPx(context: Context, widthDp: Float, heightDp: Float): Pair<Int, Int> {
    val metrics = context.resources.displayMetrics
    val density = metrics.density.coerceAtLeast(0.5f)
    val maxW = (metrics.widthPixels * 0.56f).roundToInt().coerceAtLeast(1)
    val maxH = (metrics.heightPixels * 0.14f).roundToInt().coerceAtLeast(1)
    var w = (widthDp * density).roundToInt().coerceAtLeast(1)
    var h = (heightDp * density).roundToInt().coerceAtLeast(1)
    val fit = minOf(maxW.toFloat() / w, maxH.toFloat() / h, 1f)
    w = (w * fit).roundToInt().coerceAtLeast(1)
    h = (h * fit).roundToInt().coerceAtLeast(1)
    return w to h
  }

  /** Keep each home-widget instance on its own room. Only a newly pinned widget takes the pending room. */
  private fun bindRoom(prefs: SharedPreferences, widgetId: Int): String {
    val bindings = mergedBindings(prefs)
    val key = widgetId.toString()
    val existing = bindings.optString(key, "")
    if (existing.isNotBlank()) return existing
    val pending = readString(prefs, "ddayPendingRoomId")
    val known = readJson(prefs, "ddayKnownWidgetIds")
    if (known.has(key)) {
      val legacy = readString(prefs, "ddayLegacyRoomId")
      if (legacy.isBlank() || legacy == pending) return ""
      bindings.put(key, legacy)
      writeBindings(prefs, bindings).apply()
      return legacy
    }
    val fallback = readString(prefs, "ddayRoomId")
    val room = if (pending.isNotBlank()) pending else fallback
    if (room.isBlank()) return ""
    bindings.put(key, room)
    val editor = writeBindings(prefs, bindings)
    if (pending.isNotBlank()) {
      editor.remove("ddayPendingRoomId").remove("flutter.ddayPendingRoomId")
    }
    editor.apply()
    return room
  }

  private fun mergedBindings(prefs: SharedPreferences): JSONObject {
    val merged = JSONObject()
    fun absorb(raw: String?) {
      if (raw.isNullOrBlank()) return
      try {
        val obj = JSONObject(raw)
        val keys = obj.keys()
        while (keys.hasNext()) {
          val key = keys.next()
          val value = obj.optString(key, "")
          if (value.isNotBlank()) merged.put(key, value)
        }
      } catch (_: Exception) {}
    }
    absorb(prefs.getString("ddayWidgetBindings", null))
    absorb(prefs.getString("flutter.ddayWidgetBindings", null))
    return merged
  }

  private fun writeBindings(
      prefs: SharedPreferences,
      bindings: JSONObject,
  ): SharedPreferences.Editor {
    val raw = bindings.toString()
    return prefs.edit().putString("ddayWidgetBindings", raw).putString("flutter.ddayWidgetBindings", raw)
  }

  private fun readLeftRoomIds(prefs: SharedPreferences): Set<String> {
    val raw = readString(prefs, "ddayLeftRoomIds")
    if (raw.isBlank()) return emptySet()
    return try {
      val array = JSONArray(raw)
      (0 until array.length()).map { array.optString(it) }.filter { it.isNotBlank() }.toSet()
    } catch (_: Exception) {
      emptySet()
    }
  }

  /** Widget labels follow the app language ("appLanguage"), else the phone's. */
  private fun pickText(prefs: SharedPreferences, ko: String, en: String, ja: String): String {
    val saved = readString(prefs, "appLanguage")
    val lang =
        if (saved in setOf("ko", "en", "ja")) saved
        else Locale.getDefault().language.takeIf { it in setOf("ko", "en", "ja") } ?: "en"
    return when (lang) {
      "en" -> en
      "ja" -> ja
      else -> ko
    }
  }

  /** "You left this room. Please remove this widget!" on a plain card. */
  private fun drawLeftRoom(
      context: Context,
      appWidgetManager: AppWidgetManager,
      widgetId: Int,
      prefs: SharedPreferences,
      canvasW: Float,
      canvasH: Float,
  ) {
    val scale = DdayWidgetVisuals.WIDGET_PIXELS_PER_DP
    val w = (canvasW * scale).roundToInt().coerceAtLeast(1)
    val h = (canvasH * scale).roundToInt().coerceAtLeast(1)
    val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val corner = DdayWidgetVisuals.DESIGN_CORNER_DP * scale
    canvas.drawRoundRect(
        RectF(0f, 0f, w.toFloat(), h.toFloat()),
        corner,
        corner,
        Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(235, 255, 255, 255) },
    )
    val title = pickText(prefs, "나간 방입니다.", "You left this room.", "退出したルームです。")
    val body =
        pickText(
            prefs,
            "위젯을 삭제해 주세요!",
            "Please remove this widget!",
            "ウィジェットを削除してください！",
        )
    val maxWidth = (w * 0.86f).roundToInt()
    fun layout(text: String, sizeDp: Float, bold: Boolean, argb: Int): StaticLayout {
      val paint =
          TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = sizeDp * scale
            color = argb
            typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
          }
      return StaticLayout.Builder.obtain(text, 0, text.length, paint, maxWidth)
          .setAlignment(Layout.Alignment.ALIGN_CENTER)
          .build()
    }
    val top = layout(title, 15f, true, Color.rgb(0x22, 0x2B, 0x3A))
    val bottom = layout(body, 12f, false, Color.rgb(0x7A, 0x86, 0x99))
    val gap = 6f * scale
    var y = (h - top.height - gap - bottom.height) / 2f
    val x = (w - maxWidth) / 2f
    canvas.save()
    canvas.translate(x, y)
    top.draw(canvas)
    canvas.restore()
    y += top.height + gap
    canvas.save()
    canvas.translate(x, y)
    bottom.draw(canvas)
    canvas.restore()

    val views =
        RemoteViews(context.packageName, R.layout.dday_widget).apply {
          val launchIntent =
              HomeWidgetLaunchIntent.getActivity(
                  context,
                  MainActivity::class.java,
                  Uri.parse("dearly://together"),
              )
          setOnClickPendingIntent(R.id.dday_widget_root, launchIntent)
          setOnClickPendingIntent(R.id.dday_composite, launchIntent)
          setImageViewBitmap(R.id.dday_composite, DdayWidgetVisuals.fitBitmap(bitmap, 480))
        }
    appWidgetManager.updateAppWidget(widgetId, views)
  }

  private fun readJson(prefs: SharedPreferences, key: String): JSONObject {
    val raw = readString(prefs, key)
    if (raw.isBlank()) return JSONObject()
    return try {
      JSONObject(raw)
    } catch (_: Exception) {
      JSONObject()
    }
  }

  private fun roomStr(room: JSONObject?, key: String, fallback: String): String {
    if (room == null || !room.has(key)) return fallback
    return room.optString(key, fallback)
  }

  private fun roomInt(room: JSONObject?, key: String, fallback: Int): Int {
    if (room == null || !room.has(key)) return fallback
    return room.optInt(key, fallback)
  }

  private fun readShape(prefs: SharedPreferences): String {
    // Shape picker removed — always rounded rectangle.
    return "square"
  }

  private fun normalizeSize(raw: String): String {
    return when (raw) {
      "s33", "sq", "s22", "s",
      "s42", "l",
      "s43", "xl", "s24",
      "s32", "m", "s23", "tall",
      -> raw
      else -> "s42"
    }
  }

  private fun readSize(prefs: SharedPreferences): String {
    return normalizeSize(readString(prefs, "ddayWidgetSize"))
  }

  /** Keep the pin-sheet bitmap under the Binder limit. */
  private fun scaleForPinSheet(source: Bitmap, isPixel: Boolean): Bitmap {
    val maxEdge = 420
    val longest = max(source.width, source.height)
    if (longest <= maxEdge) return source
    val scale = maxEdge.toFloat() / longest
    val w = (source.width * scale).roundToInt().coerceAtLeast(1)
    val h = (source.height * scale).roundToInt().coerceAtLeast(1)
    val scaled = Bitmap.createScaledBitmap(source, w, h, !isPixel)
    if (scaled != source) source.recycle()
    return scaled
  }

  /**
   * Home-screen bitmap is ~900px wide. Putting that in RemoteViews blows the
   * Binder limit, and the old 480px cap is what Galaxy then stretches.
   * The launcher reads this PNG instead, at the same card size as iPhone.
   */
  private fun publishTogetherImage(context: Context, widgetId: Int, bitmap: Bitmap): Uri {
    val dir = File(context.cacheDir, "widget_images")
    if (!dir.exists()) dir.mkdirs()
    val file = File(dir, "together_${widgetId}_${System.currentTimeMillis()}.png")
    FileOutputStream(file).use { out ->
      if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) {
        file.delete()
        throw IllegalStateException("png compress failed")
      }
    }
    dir.listFiles()?.forEach { old ->
      if (old.name.startsWith("together_${widgetId}_") && old.name != file.name) old.delete()
    }
    val uri =
        FileProvider.getUriForFile(
            context,
            "${context.packageName}.widgetfileprovider",
            file,
        )
    grantWidgetImage(context, uri)
    return uri
  }

  private fun grantWidgetImage(context: Context, uri: Uri) {
    val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
    val resolved =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
          context.packageManager.queryIntentActivities(
              home,
              PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()),
          )
        } else {
          @Suppress("DEPRECATION")
          context.packageManager.queryIntentActivities(home, PackageManager.MATCH_DEFAULT_ONLY)
        }
    val packages = resolved.map { it.activityInfo.packageName }.toMutableSet()
    packages.add("com.sec.android.app.launcher")
    packages.add("com.google.android.apps.nexuslauncher")
    val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
    for (pkg in packages) {
      try {
        context.grantUriPermission(pkg, uri, flags)
      } catch (_: Exception) {
        // Launcher package is not on this device.
      }
    }
  }

  private fun deleteTogetherImages(context: Context, widgetId: Int) {
    val dir = File(context.cacheDir, "widget_images")
    dir.listFiles()?.forEach { file ->
      if (file.name.startsWith("together_${widgetId}_")) file.delete()
    }
  }

  companion object {
    private const val ACTION_NEW_DAY = "com.quotation.quotation.ACTION_TOGETHER_NEW_DAY"
    private const val TAG = "DdayWidget"
  }

  private fun readString(prefs: SharedPreferences, key: String): String {
    return prefs.getString(key, null)
        ?: prefs.getString("flutter.$key", null).orEmpty()
  }

  private fun readInt(prefs: SharedPreferences, key: String, default: Int): Int {
    return try {
      when (val raw = prefs.all[key] ?: prefs.all["flutter.$key"]) {
        is Int -> raw
        is Long -> raw.toInt()
        is String -> raw.toIntOrNull() ?: default
        else -> default
      }
    } catch (_: Exception) {
      default
    }
  }
}
