package com.example.todo_app.widget
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import com.example.todo_app.R
import org.json.JSONArray
class TaskWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return TaskRemoteViewsFactory(this.applicationContext, intent)
    }
}
class TaskRemoteViewsFactory(private val context: Context, intent: Intent) : RemoteViewsService.RemoteViewsFactory {
    private val appWidgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
    private var taskList = mutableListOf<TaskItem>()
    private var categoryId: String? = null
    override fun onCreate() {}
    override fun onDataSetChanged() {
        taskList.clear()
        val prefs = HomeWidgetPlugin.getData(context)
        categoryId = prefs.getString("widget_${appWidgetId}_category", null)
        if (categoryId == null) return
        val catData = prefs.getString("categories", "[]")
        try {
            val arr = JSONArray(catData)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (obj.getString("id") == categoryId) {
                    val tasks = obj.getJSONArray("tasks")
                    for (j in 0 until tasks.length()) {
                        val taskObj = tasks.getJSONObject(j)
                        val isComplete = taskObj.optBoolean("isCompleted", false)
                        if (!isComplete) {
                            taskList.add(TaskItem(taskObj.getString("id"), taskObj.getString("title")))
                        }
                    }
                    break
                }
            }
        } catch (e: Exception) { e.printStackTrace() }
    }
    override fun onDestroy() { taskList.clear() }
    override fun getCount(): Int = taskList.size
    override fun getViewAt(position: Int): RemoteViews {
        val task = taskList[position]
        val views = RemoteViews(context.packageName, R.layout.widget_task_item)
        views.setTextViewText(R.id.task_title, task.title)
        val fillInIntent = Intent()
        fillInIntent.putExtra("taskId", task.id)
        fillInIntent.putExtra("catId", categoryId)
        views.setOnClickFillInIntent(R.id.task_check, fillInIntent)
        views.setOnClickFillInIntent(R.id.task_title, fillInIntent)
        return views
    }
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = position.toLong()
    override fun hasStableIds(): Boolean = true
    data class TaskItem(val id: String, val title: String)
}
