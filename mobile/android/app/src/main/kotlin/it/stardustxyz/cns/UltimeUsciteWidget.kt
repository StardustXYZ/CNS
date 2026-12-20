package it.stardustxyz.cns

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home screen widget "Ultime uscite": the last Novità, written by the app (lib/data/home_widget_sync.dart). */
class UltimeUsciteWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val density = context.resources.displayMetrics.density
        val titles = (1..3).map { widgetData.getString("novita_${it}_titolo", null) }
        for (id in appWidgetIds) {
            // 58 dp are the margins and the title, then 50 dp for each release
            val room = appWidgetManager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
            val fitting = if (room == 0) 3 else ((room - 58) / 50).coerceIn(1, 3)
            val views = RemoteViews(context.packageName, R.layout.widget_ultime_uscite).apply {
                setImageViewBitmap(R.id.widget_disco, DisegniWidget.vinyl((22 * density).toInt()))
                setTextViewText(R.id.widget_righe, widgetData.getString("novita_testo", null) ?: "Apri CNS per vedere le novità.")
                setViewVisibility(R.id.widget_righe, if (titles[0] == null) View.VISIBLE else View.GONE)
                for ((i, title) in titles.withIndex()) {
                    val n = i + 1
                    setViewVisibility(ROWS[i], if (title != null && n <= fitting) View.VISIBLE else View.GONE)
                    setTextViewText(TITLES[i], title ?: "")
                    setTextViewText(DETAILS[i], widgetData.getString("novita_${n}_dettaglio", null) ?: "")
                    setImageViewBitmap(
                        COVERS[i],
                        DisegniWidget.cover(widgetData.getString("novita_${n}_tipo", null), (40 * density).toInt()),
                    )
                }
                setOnClickPendingIntent(
                    R.id.widget_radice,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("cns://novita")),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    /** Resized on the home screen: drawn again for the new space. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) = onUpdate(context, appWidgetManager, intArrayOf(appWidgetId))

    private companion object {
        val ROWS = intArrayOf(R.id.widget_riga_1, R.id.widget_riga_2, R.id.widget_riga_3)
        val TITLES = intArrayOf(R.id.widget_titolo_1, R.id.widget_titolo_2, R.id.widget_titolo_3)
        val DETAILS = intArrayOf(R.id.widget_dettaglio_1, R.id.widget_dettaglio_2, R.id.widget_dettaglio_3)
        val COVERS = intArrayOf(R.id.widget_copertina_1, R.id.widget_copertina_2, R.id.widget_copertina_3)
    }
}
