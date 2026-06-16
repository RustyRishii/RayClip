package io.rayclip.android

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

class BatteryWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        updateWidgets(context, appWidgetManager, appWidgetIds)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            updateAll(context)
        }
    }

    companion object {
        private const val ACTION_REFRESH = "io.rayclip.android.BATTERY_WIDGET_REFRESH"

        fun updateAll(context: Context) {
            val appContext = context.applicationContext
            val manager = AppWidgetManager.getInstance(appContext)
            val ids = manager.getAppWidgetIds(ComponentName(appContext, BatteryWidgetProvider::class.java))
            if (ids.isNotEmpty()) updateWidgets(appContext, manager, ids)
        }

        private fun updateWidgets(
            context: Context,
            manager: AppWidgetManager,
            ids: IntArray,
        ) {
            ids.forEach { widgetId ->
                manager.updateAppWidget(widgetId, buildViews(context))
            }
        }

        private fun buildViews(context: Context): RemoteViews {
            val snapshot = BatterySnapshotStore.load(context)
            val views = RemoteViews(context.packageName, R.layout.widget_battery)
            val openApp = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val refresh = PendingIntent.getBroadcast(
                context,
                1,
                Intent(context, BatteryWidgetProvider::class.java).setAction(ACTION_REFRESH),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

            views.setOnClickPendingIntent(R.id.widget_root, openApp)
            views.setOnClickPendingIntent(R.id.widget_refresh, refresh)
            bindReading(
                context = context,
                views = views,
                reading = snapshot.local,
                labelId = R.id.widget_local_label,
                valueId = R.id.widget_local_value,
                statusId = R.id.widget_local_status,
                progressId = R.id.widget_local_progress,
            )
            bindReading(
                context = context,
                views = views,
                reading = snapshot.peer,
                labelId = R.id.widget_peer_label,
                valueId = R.id.widget_peer_value,
                statusId = R.id.widget_peer_status,
                progressId = R.id.widget_peer_progress,
            )
            return views
        }

        private fun bindReading(
            context: Context,
            views: RemoteViews,
            reading: BatterySnapshotStore.Reading,
            labelId: Int,
            valueId: Int,
            statusId: Int,
            progressId: Int,
        ) {
            val percent = reading.percent
            views.setTextViewText(labelId, reading.name)
            views.setTextViewText(valueId, percent?.let { "$it%" } ?: "--%")
            views.setTextViewText(statusId, statusText(context, reading))
            views.setViewVisibility(progressId, if (percent == null) View.INVISIBLE else View.VISIBLE)
            views.setProgressBar(progressId, 100, percent ?: 0, false)
        }

        private fun statusText(context: Context, reading: BatterySnapshotStore.Reading): String =
            when {
                reading.percent == null -> context.getString(R.string.battery_widget_waiting)
                reading.charging -> context.getString(R.string.battery_widget_charging)
                else -> context.getString(R.string.battery_widget_on_battery)
            }
    }
}
