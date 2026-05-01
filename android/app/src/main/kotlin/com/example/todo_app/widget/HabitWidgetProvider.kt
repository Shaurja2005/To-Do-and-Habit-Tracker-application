package com.example.todo_app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import com.example.todo_app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

/**
 * AppWidget provider for the Habit widget.
 *
 * Mirrors all fixes applied to TaskWidgetProvider:
 *  1. Unique PendingIntent requestCode per widget (appWidgetId).
 *  2. Package-qualified action string.
 *  3. Deleted-group detection → graceful reconfigure layout.
 */
class HabitWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: android.content.SharedPreferences
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs   = HomeWidgetPlugin.getData(context)
            val groupId = prefs.getString("widget_${appWidgetId}_group", null)
            val title   = prefs.getString("widget_${appWidgetId}_title", context.getString(R.string.widget_default_habit_title))

            // ── Deleted-state guard ────────────────────────────────────────────
            if (groupId != null && !groupExists(prefs, groupId)) {
                showDeletedState(context, appWidgetManager, appWidgetId)
                return
            }

            // ── Normal state ───────────────────────────────────────────────────
            val views = RemoteViews(context.packageName, R.layout.widget_habit)
            views.setTextViewText(R.id.widget_habit_title, title ?: "Today's Habits")

            val serviceIntent = Intent(context, HabitWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            views.setRemoteAdapter(R.id.widget_habit_list, serviceIntent)
            views.setEmptyView(R.id.widget_habit_list, R.id.widget_habit_empty)

            // ── PendingIntent template (BUG FIX) ──────────────────────────────
            // Offset habit widget IDs by 10_000 so they never collide with
            // task widget IDs in PendingIntent.getBroadcast's requestCode space.
            val templateIntent = Intent(context, WidgetActionReceiver::class.java).apply {
                action = WidgetActionReceiver.ACTION_HABIT_CLICK
            }
            val pendingTemplate = PendingIntent.getBroadcast(
                context,
                appWidgetId + 10_000,                                  // ← unique, non-colliding
                templateIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            )
            views.setPendingIntentTemplate(R.id.widget_habit_list, pendingTemplate)

            appWidgetManager.updateAppWidget(appWidgetId, views)
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.widget_habit_list)
        }

        // ── Helpers ────────────────────────────────────────────────────────────

        private fun groupExists(
            prefs: android.content.SharedPreferences,
            groupId: String
        ): Boolean {
            return try {
                val arr = JSONArray(prefs.getString("habitGroups", "[]") ?: "[]")
                (0 until arr.length()).any {
                    arr.getJSONObject(it).optString("id") == groupId
                }
            } catch (_: Exception) {
                false
            }
        }

        private fun showDeletedState(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_deleted)

            val configIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val configPi = PendingIntent.getActivity(
                context,
                appWidgetId + 60_000,                                  // ← unique offset for habit widgets
                configIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_deleted_root, configPi)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
