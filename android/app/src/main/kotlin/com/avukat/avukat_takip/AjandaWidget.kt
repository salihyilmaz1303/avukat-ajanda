package com.avukat.avukat_takip

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/// Ana ekran widget'ı: yaklaşan duruşmalar ve süreler.
/// Metni uygulama hazırlar (FlutterSharedPreferences içinde).
class AjandaWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) guncelle(context, appWidgetManager, id)
    }

    companion object {
        fun hepsiniGuncelle(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, AjandaWidget::class.java))
            for (id in ids) guncelle(context, m, id)
        }

        private fun guncelle(context: Context, m: AppWidgetManager, id: Int) {
            val p = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val v = RemoteViews(context.packageName, R.layout.ajanda_widget)
            p.getString("flutter.widget_baslik", null)?.let { v.setTextViewText(R.id.widget_baslik, it) }
            p.getString("flutter.widget_icerik", null)?.let { v.setTextViewText(R.id.widget_icerik, it) }
            p.getString("flutter.widget_alt", null)?.let { v.setTextViewText(R.id.widget_alt, it) }
            val ac = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                0,
                ac,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            v.setOnClickPendingIntent(R.id.widget_kok, pi)
            m.updateAppWidget(id, v)
        }
    }
}
