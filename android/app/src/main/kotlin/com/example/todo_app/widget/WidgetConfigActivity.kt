package com.example.todo_app.widget
import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.widget.ArrayAdapter
import android.widget.ListView
import com.example.todo_app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
class WidgetConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        setContentView(R.layout.activity_widget_config)
        val intent = intent
        val extras = intent.extras
        if (extras != null) {
            appWidgetId = extras.getInt(
                AppWidgetManager.EXTRA_APPWIDGET_ID,
                AppWidgetManager.INVALID_APPWIDGET_ID
            )
        }
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        val widgetInfo = AppWidgetManager.getInstance(this).getAppWidgetInfo(appWidgetId)
        val isTaskWidget = widgetInfo.provider.shortClassName.contains("TaskWidgetProvider")
        val prefs = HomeWidgetPlugin.getData(this)
        val itemsList = mutableListOf<SelectableItem>()
        try {
            if (isTaskWidget) {
                val catData = prefs.getString("categories", "[]")
                val arr = JSONArray(catData)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    itemsList.add(SelectableItem(obj.getString("id"), obj.getString("name")))
                }
            } else {
                val habData = prefs.getString("habitGroups", "[]")
                val arr = JSONArray(habData)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    itemsList.add(SelectableItem(obj.getString("id"), obj.getString("name")))
                }
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
        val listView = findViewById<ListView>(R.id.config_list_view)
        val emptyView = findViewById<android.widget.TextView>(R.id.config_empty_view)
        val configTitle = findViewById<android.widget.TextView>(R.id.config_title)

        if (itemsList.isEmpty()) {
            listView.visibility = android.view.View.GONE
            emptyView.visibility = android.view.View.VISIBLE
            configTitle.visibility = android.view.View.GONE
        } else {
            listView.visibility = android.view.View.VISIBLE
            emptyView.visibility = android.view.View.GONE
            configTitle.visibility = android.view.View.VISIBLE
        }

        val adapter = ArrayAdapter(this, android.R.layout.simple_list_item_1, itemsList.map { it.name })
        listView.adapter = adapter
        listView.setOnItemClickListener { _, _, position, _ ->
            val selected = itemsList[position]
            val prefsEditor = prefs.edit()
            if (isTaskWidget) {
                prefsEditor.putString("widget_${appWidgetId}_category", selected.id)
                prefsEditor.putString("widget_${appWidgetId}_title", selected.name)
            } else {
                prefsEditor.putString("widget_${appWidgetId}_group", selected.id)
                prefsEditor.putString("widget_${appWidgetId}_title", selected.name)
            }
            prefsEditor.apply()
            val appWidgetManager = AppWidgetManager.getInstance(this)
            if (isTaskWidget) {
                TaskWidgetProvider.updateAppWidget(this, appWidgetManager, appWidgetId)
            } else {
                HabitWidgetProvider.updateAppWidget(this, appWidgetManager, appWidgetId)
            }
            val resultValue = Intent()
            resultValue.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            setResult(RESULT_OK, resultValue)
            finish()
        }
    }
    data class SelectableItem(val id: String, val name: String)
}
