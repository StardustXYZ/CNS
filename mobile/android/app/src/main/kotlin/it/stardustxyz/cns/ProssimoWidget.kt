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

/** Home screen widget "Prossimo da recuperare": the next release of the bookmark, written by the app. */
class ProssimoWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val artistId = widgetData.getString("prossimo_id", null)
        val link = if (artistId.isNullOrEmpty()) "cns://recuperando" else "cns://artista/$artistId"
        val kind = widgetData.getString("prossimo_tipo", null)
        val done = widgetData.getString("prossimo_fatte", null)?.toIntOrNull() ?: 0
        val total = widgetData.getString("prossimo_totale", null)?.toIntOrNull() ?: 0
        val density = context.resources.displayMetrics.density
        val cover = (64 * density).toInt()
        for (id in appWidgetIds) {
            val room = appWidgetManager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 330)
            val bookmark = if (total > 0) View.VISIBLE else View.GONE
            val views = RemoteViews(context.packageName, R.layout.widget_prossimo).apply {
                setTextViewText(R.id.widget_titolo_uscita, widgetData.getString("prossimo_titolo", null) ?: "Apri CNS")
                setTextViewText(
                    R.id.widget_dettaglio,
                    widgetData.getString("prossimo_dettaglio", null) ?: "per vedere cosa ascoltare dopo.",
                )
                setImageViewBitmap(
                    R.id.widget_copertina,
                    if (kind.isNullOrEmpty()) DisegniWidget.vinyl(cover) else DisegniWidget.cover(kind, cover),
                )
                setViewVisibility(R.id.widget_solco, bookmark)
                setViewVisibility(R.id.widget_piede, bookmark)
                if (total > 0) {
                    val width = ((room - 36).coerceAtLeast(80) * density).toInt()
                    setImageViewBitmap(R.id.widget_solco, DisegniWidget.groove(done, total, width, density))
                }
                setOnClickPendingIntent(
                    R.id.widget_radice,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(link)),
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
}
