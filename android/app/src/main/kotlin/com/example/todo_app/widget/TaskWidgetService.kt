package com.example.todo_app.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.example.todo_app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

class TaskWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return TaskRemoteViewsFactory(applicationContext, intent)
    }
}

class TaskRemoteViewsFactory(
    private val context: Context,
    intent: Intent
) : RemoteViewsService.RemoteViewsFactory {

    private val appWidgetId = intent.getIntExtra(
        AppWidgetManager.EXTRA_APPWIDGET_ID,
        AppWidgetManager.INVALID_APPWIDGET_ID
    )

    private var taskList   = mutableListOf<TaskItem>()
    private var categoryId: String? = null

    // ── RemoteViewsFactory lifecycle ───────────────────────────────────────────

    override fun onCreate() { /* no-op */ }

    override fun onDestroy() {
        taskList.clear()
    }

    /**
     * Called by the framework whenever notifyAppWidgetViewDataChanged() fires.
     * This runs on a background thread — safe to do SharedPreferences I/O here.
     *
     * FIX: Previously the factory returned silently when categoryId was null,
     * leaving the list empty with no signal to the user.  Now we also handle
     * the case where the category WAS configured but has since been deleted —
     * the provider's deleted-state guard handles the top-level layout switch,
     * but the factory must still clear gracefully so the list shows the empty
     * view (R.id.widget_task_empty) rather than stale rows from the last render.
     */
    override fun onDataSetChanged() {
        taskList.clear()

        val prefs = HomeWidgetPlugin.getData(context)
        categoryId = prefs.getString("widget_${appWidgetId}_category", null)

        // No category linked yet (fresh widget) → leave list empty.
        if (categoryId == null) return

        val catData = prefs.getString("categories", "[]") ?: "[]"

        try {
            val arr = JSONArray(catData)
            for (i in 0 until arr.length()) {
                val cat = arr.getJSONObject(i)
                if (cat.optString("id") != categoryId) continue

                val tasks = cat.optJSONArray("tasks") ?: break
                for (j in 0 until tasks.length()) {
                    val t = tasks.getJSONObject(j)
                    // Only surface incomplete tasks — completed ones clutter the widget.
                    if (!t.optBoolean("isCompleted", false)) {
                        taskList.add(TaskItem(t.getString("id"), t.getString("title")))
                    }
                }
                break // Found matching category — no need to keep iterating.
            }
            // If we fell through the loop without a match, the category was deleted.
            // taskList remains empty → the provider's deleted-state guard takes over
            // on the next updateAppWidget call.
        } catch (e: Exception) {
            e.printStackTrace()
            // Leave taskList empty so the widget shows the empty view instead of crashing.
        }
    }

    // ── Row rendering ──────────────────────────────────────────────────────────

    override fun getCount(): Int = taskList.size

    override fun getViewAt(position: Int): RemoteViews {
        // Guard against race conditions between getCount() and getViewAt().
        if (position >= taskList.size) return loadingView!!

        val task  = taskList[position]
        val views = RemoteViews(context.packageName, R.layout.widget_task_item)

        views.setTextViewText(R.id.task_title, task.title)

        // FillInIntent is merged with the PendingIntent template set on the ListView
        // in TaskWidgetProvider.  We supply the row-specific extras here; the
        // template provides the action + package context.
        val fillIn = Intent().apply {
            putExtra("taskId", task.id)
            putExtra("catId", categoryId)
        }
        // Both the checkbox icon AND the title row trigger task completion —
        // gives users a large tap target on a small widget.
        views.setOnClickFillInIntent(R.id.task_check, fillIn)
        views.setOnClickFillInIntent(R.id.task_title, fillIn)

        return views
    }

    override fun getLoadingView(): RemoteViews = RemoteViews(context.packageName, R.layout.widget_task_item)
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = taskList.getOrNull(position)?.id.hashCode().toLong()
    // Stable IDs let the framework animate row changes instead of full redraws.
    override fun hasStableIds(): Boolean = true

    // ── Data model ─────────────────────────────────────────────────────────────

    data class TaskItem(val id: String, val title: String)
}
