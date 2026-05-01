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
 * AppWidget provider for the Task widget.
 *
 * Key fixes vs. original:
 *  1. PendingIntent requestCode uses appWidgetId → each widget gets its own
 *     intent, preventing cross-widget contamination when multiple widgets exist.
 *  2. Package-qualified action string matches WidgetActionReceiver + manifest.
 *  3. Detects deleted categories and renders a graceful "reconfigure" layout
 *     instead of an empty or crash state.
 */
class TaskWidgetProvider : HomeWidgetProvider() {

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
            val prefs     = HomeWidgetPlugin.getData(context)
            val catId     = prefs.getString("widget_${appWidgetId}_category", null)
            val title     = prefs.getString("widget_${appWidgetId}_title", context.getString(R.string.widget_default_task_title))

            // ── Deleted-state guard ────────────────────────────────────────────
            // catId is set but the category no longer exists → show reconfigure UI.
            if (catId != null && !categoryExists(prefs, catId)) {
                showDeletedState(context, appWidgetManager, appWidgetId)
                return
            }

            // ── Normal state ───────────────────────────────────────────────────
            val views = RemoteViews(context.packageName, R.layout.widget_task)
            views.setTextViewText(R.id.widget_category_title, title ?: "Tasks")

            // Remote adapter — data is driven by TaskWidgetService / TaskRemoteViewsFactory.
            val serviceIntent = Intent(context, TaskWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                // Make the intent unique per widget so Android doesn't reuse a cached factory.
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            views.setRemoteAdapter(R.id.widget_task_list, serviceIntent)
            views.setEmptyView(R.id.widget_task_list, R.id.widget_task_empty)

            // ── PendingIntent template (BUG FIX) ──────────────────────────────
            // requestCode MUST be unique per widget.  Using 0 (original) means
            // every widget on the home screen shares the same PendingIntent and
            // only the last one written "wins".  appWidgetId is unique per widget.
            val templateIntent = Intent(context, WidgetActionReceiver::class.java).apply {
                action = WidgetActionReceiver.ACTION_TASK_CLICK
            }
            val pendingTemplate = PendingIntent.getBroadcast(
                context,
                appWidgetId,                                           // ← unique per widget
                templateIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            )
            views.setPendingIntentTemplate(R.id.widget_task_list, pendingTemplate)

            appWidgetManager.updateAppWidget(appWidgetId, views)
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.widget_task_list)
        }

        // ── Helpers ────────────────────────────────────────────────────────────

        private fun categoryExists(
            prefs: android.content.SharedPreferences,
            categoryId: String
        ): Boolean {
            return try {
                val arr = JSONArray(prefs.getString("categories", "[]") ?: "[]")
                (0 until arr.length()).any {
                    arr.getJSONObject(it).optString("id") == categoryId
                }
            } catch (_: Exception) {
                false
            }
        }

        /**
         * Renders a fullscreen "Category deleted — tap to reconfigure" layout.
         * Tapping the widget launches WidgetConfigActivity so the user can
         * re-link it to an existing category.
         */
        private fun showDeletedState(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_deleted)

            val configIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                // FLAG_ACTIVITY_NEW_TASK is required when starting an Activity from
                // a non-Activity context (BroadcastReceiver / AppWidgetProvider).
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            // Use a large offset so task/habit IDs never collide in the same PendingIntent pool.
            val configPi = PendingIntent.getActivity(
                context,
                appWidgetId + 50_000,
                configIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_deleted_root, configPi)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
