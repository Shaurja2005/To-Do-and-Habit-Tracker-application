package com.example.todo_app.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.example.todo_app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

class HabitWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return HabitRemoteViewsFactory(applicationContext, intent)
    }
}

class HabitRemoteViewsFactory(
    private val context: Context,
    intent: Intent
) : RemoteViewsService.RemoteViewsFactory {

    private val appWidgetId = intent.getIntExtra(
        AppWidgetManager.EXTRA_APPWIDGET_ID,
        AppWidgetManager.INVALID_APPWIDGET_ID
    )

    private var habitList = mutableListOf<HabitItem>()
    private var groupId: String? = null

    // Reuse a single formatter — SimpleDateFormat is expensive to construct.
    private val dateFormatter = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).apply {
        // Use device's local timezone so "today" matches what the user sees in-app.
        timeZone = TimeZone.getDefault()
    }

    // ── RemoteViewsFactory lifecycle ───────────────────────────────────────────

    override fun onCreate() { /* no-op */ }

    override fun onDestroy() {
        habitList.clear()
    }

    /**
     * Populates [habitList] with habits that are still UNMARKED today.
     *
     * Status values mirror the Dart side:
     *   0 = unmarked  (show in widget)
     *   1 = completed (hide)
     *   2 = failed    (hide)
     *
     * FIX: Original code parsed status as Int but JSON stored by Flutter may
     * write it as a String in some serialisation paths.  We now safely coerce
     * either type.  We also guard against deleted groups the same way
     * TaskRemoteViewsFactory does.
     */
    override fun onDataSetChanged() {
        habitList.clear()

        val prefs = HomeWidgetPlugin.getData(context)
        groupId = prefs.getString("widget_${appWidgetId}_group", null)
        if (groupId == null) return

        val habData  = prefs.getString("habitGroups", "[]") ?: "[]"
        val todayStr = dateFormatter.format(Date())

        try {
            val arr = JSONArray(habData)
            for (i in 0 until arr.length()) {
                val group = arr.getJSONObject(i)
                if (group.optString("id") != groupId) continue

                val habits = group.optJSONArray("habits") ?: break
                for (j in 0 until habits.length()) {
                    val h       = habits.getJSONObject(j)
                    val id      = h.getString("id")
                    val title   = h.getString("title")
                    val statuses = h.optJSONObject("statuses")

                    // Safely coerce status: JSON may hold int or string.
                    val status: Int = if (statuses != null && statuses.has(todayStr)) {
                        when (val raw = statuses.get(todayStr)) {
                            is Int    -> raw
                            is String -> raw.toIntOrNull() ?: 0
                            else      -> 0
                        }
                    } else 0

                    // Only unmarked habits belong in the widget's to-do list.
                    if (status == 0) {
                        habitList.add(HabitItem(id, title))
                    }
                }
                break
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    // ── Row rendering ──────────────────────────────────────────────────────────

    override fun getCount(): Int = habitList.size

    override fun getViewAt(position: Int): RemoteViews {
        if (position >= habitList.size) return getLoadingView()!!

        val habit = habitList[position]
        val views = RemoteViews(context.packageName, R.layout.widget_habit_item)

        views.setTextViewText(R.id.habit_title, habit.title)

        // ✅ Check button → status 1 (completed)
        val intentCheck = Intent().apply {
            putExtra("habitId", habit.id)
            putExtra("groupId", groupId)
            putExtra("status", "1")
        }
        views.setOnClickFillInIntent(R.id.habit_btn_check, intentCheck)

        // ✗ Cross button → status 2 (failed/skipped)
        val intentCross = Intent().apply {
            putExtra("habitId", habit.id)
            putExtra("groupId", groupId)
            putExtra("status", "2")
        }
        views.setOnClickFillInIntent(R.id.habit_btn_cross, intentCross)

        return views
    }

    override fun getLoadingView(): RemoteViews = RemoteViews(context.packageName, R.layout.widget_habit_item)
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = habitList.getOrNull(position)?.id.hashCode().toLong()
    override fun hasStableIds(): Boolean = true

    // ── Data model ─────────────────────────────────────────────────────────────

    data class HabitItem(val id: String, val title: String)
}
