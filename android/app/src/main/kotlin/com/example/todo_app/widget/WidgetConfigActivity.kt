package com.example.todo_app.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.TextView
import com.example.todo_app.R
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

/**
 * Configuration activity shown when the user places a new Task or Habit widget.
 *
 * The user selects which category / habit-group this widget instance should
 * track.  On selection, widget data is persisted to HomeWidget SharedPrefs and
 * the appropriate provider triggers an immediate render.
 *
 * Fixes vs. original:
 *  - setResult(RESULT_CANCELED) is set early so pressing Back doesn't leave
 *    a ghost widget (Android requirement).
 *  - isTaskWidget detection uses canonical class name comparison instead of
 *    string.contains() to be refactor-safe.
 *  - Empty state shows a helpful message and a "Go to app" CTA instead of
 *    just hiding the list.
 *  - Activity uses a transparent/dialog theme (set in AndroidManifest) so the
 *    home screen is visible behind the picker, matching modern widget UX.
 */
class WidgetConfigActivity : Activity() {

    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // REQUIRED: set CANCELED early — if user presses Back, the widget is
        // removed from the home screen automatically by the launcher.
        setResult(RESULT_CANCELED)

        appWidgetId = intent.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        setContentView(R.layout.activity_widget_config)

        val widgetInfo    = AppWidgetManager.getInstance(this).getAppWidgetInfo(appWidgetId)
        // Compare full class names — more robust than contains("TaskWidgetProvider").
        val isTaskWidget  = widgetInfo.provider.className == TaskWidgetProvider::class.java.name

        val prefs         = HomeWidgetPlugin.getData(this)
        val items         = buildItemList(prefs, isTaskWidget)

        // ── Views ──────────────────────────────────────────────────────────────
        val configTitle   = findViewById<TextView>(R.id.config_title)
        val listView      = findViewById<ListView>(R.id.config_list_view)
        val emptyView     = findViewById<TextView>(R.id.config_empty_view)
        val openAppBtn    = findViewById<View>(R.id.config_open_app_btn)

        if (items.isEmpty()) {
            // Nothing to pick — tell the user to create data in the app first.
            listView.visibility    = View.GONE
            configTitle.visibility = View.GONE
            emptyView.visibility   = View.VISIBLE
            openAppBtn.visibility  = View.VISIBLE

            emptyView.text = if (isTaskWidget)
                getString(R.string.widget_config_empty_tasks)
            else
                getString(R.string.widget_config_empty_habits)

            openAppBtn.setOnClickListener {
                // Deep-link into the app's main screen.
                val launch = packageManager.getLaunchIntentForPackage(packageName)
                launch?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(launch)
                finish()
            }
        } else {
            listView.visibility    = View.VISIBLE
            configTitle.visibility = View.VISIBLE
            emptyView.visibility   = View.GONE
            openAppBtn.visibility  = View.GONE

            configTitle.text = if (isTaskWidget)
                getString(R.string.widget_config_title_tasks)
            else
                getString(R.string.widget_config_title_habits)

            val adapter = ArrayAdapter(
                this,
                android.R.layout.simple_list_item_1,
                items.map { it.name }
            )
            listView.adapter = adapter

            listView.setOnItemClickListener { _, _, position, _ ->
                val selected = items[position]
                prefs.edit().apply {
                    if (isTaskWidget) {
                        putString("widget_${appWidgetId}_category", selected.id)
                    } else {
                        putString("widget_${appWidgetId}_group", selected.id)
                    }
                    putString("widget_${appWidgetId}_title", selected.name)
                    apply()
                }

                val mgr = AppWidgetManager.getInstance(this)
                if (isTaskWidget) {
                    TaskWidgetProvider.updateAppWidget(this, mgr, appWidgetId)
                } else {
                    HabitWidgetProvider.updateAppWidget(this, mgr, appWidgetId)
                }

                setResult(RESULT_OK, Intent().apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                })
                finish()
            }
        }
    }

    // ── Helpers ────────────────────────────────────────────────────────────────

    private fun buildItemList(
        prefs: android.content.SharedPreferences,
        isTaskWidget: Boolean
    ): List<SelectableItem> {
        val list = mutableListOf<SelectableItem>()
        return try {
            val key  = if (isTaskWidget) "categories" else "habitGroups"
            val json = prefs.getString(key, "[]") ?: "[]"
            val arr  = JSONArray(json)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                list.add(SelectableItem(obj.getString("id"), obj.getString("name")))
            }
            list
        } catch (e: Exception) {
            e.printStackTrace()
            list
        }
    }

    data class SelectableItem(val id: String, val name: String)
}
