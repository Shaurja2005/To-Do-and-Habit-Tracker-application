package com.example.todo_app.widget
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import com.example.todo_app.R
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
class HabitWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return HabitRemoteViewsFactory(this.applicationContext, intent)
    }
}
class HabitRemoteViewsFactory(private val context: Context, intent: Intent) : RemoteViewsService.RemoteViewsFactory {
    private val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
    private var habitList = mutableListOf<HabitItem>()
    private var groupId: String? = null
    override fun onCreate() {}
    override fun onDataSetChanged() {
        habitList.clear()
        val prefs = HomeWidgetPlugin.getData(context)
        groupId = prefs.getString("widget_${appWidgetId}_group", null)
        if (groupId == null) return
        val habData = prefs.getString("habitGroups", "[]")
        val todayStr = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault()).format(Date())
        try {
            val arr = JSONArray(habData)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (obj.getString("id") == groupId) {
                    val habits = obj.getJSONArray("habits")
                    for (j in 0 until habits.length()) {
                        val hObj = habits.getJSONObject(j)
                        val id = hObj.getString("id")
                        val title = hObj.getString("title")
                        val statuses = hObj.optJSONObject("statuses")
                        var status = 0 // unmarked
                        if (statuses != null && statuses.has(todayStr)) {
                            status = statuses.getInt(todayStr)
                        }
                        if (status == 0) { // Only show unmarked
                            habitList.add(HabitItem(id, title))
                        }
                    }
                    break
                }
            }
        } catch (e: Exception) { e.printStackTrace() }
    }
    override fun onDestroy() { habitList.clear() }
    override fun getCount(): Int = habitList.size
    override fun getViewAt(position: Int): RemoteViews {
        val habit = habitList[position]
        val views = RemoteViews(context.packageName, R.layout.widget_habit_item)
        views.setTextViewText(R.id.habit_title, habit.title)
        val intentCheck = Intent()
        intentCheck.putExtra("habitId", habit.id)
        intentCheck.putExtra("groupId", groupId)
        intentCheck.putExtra("status", "1") // 1 = completed
        views.setOnClickFillInIntent(R.id.habit_btn_check, intentCheck)
        val intentCross = Intent()
        intentCross.putExtra("habitId", habit.id)
        intentCross.putExtra("groupId", groupId)
        intentCross.putExtra("status", "2") // 2 = incomplete
        views.setOnClickFillInIntent(R.id.habit_btn_cross, intentCross)
        return views
    }
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = position.toLong()
    override fun hasStableIds(): Boolean = true
    data class HabitItem(val id: String, val title: String)
}
