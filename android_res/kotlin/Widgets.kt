package com.fajr.fajr_alarm

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

abstract class Base(private val layout: Int, private val all: Boolean) : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager,
                          appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val rows = (widgetData.getString("times", "") ?: "").split("\n")
            .map { it.split(";") }.filter { it.size == 3 }
        val i = rows.indexOfFirst { it[0].toLong() > System.currentTimeMillis() }
        val text = when {
            i < 0 -> "افتح التطبيق"
            all -> rows.drop(i - i % 5).take(5).joinToString("\n") { "${it[1]}   ${it[2]}" }
            else -> "${rows[i][1]}\n${rows[i][2]}"
        }
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, layout)
            views.setTextViewText(R.id.text, text)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

class NextWidget : Base(R.layout.w_next, false)
class ListWidget : Base(R.layout.w_list, true)
class MiniWidget : Base(R.layout.w_mini, false)
