package com.example.todo_app.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetBackgroundIntent

/**
 * Receives taps from widget interactive elements and forwards them to the
 * Flutter background isolate via HomeWidgetBackgroundIntent.
 *
 * Actions are package-qualified to satisfy Android 14+ (API 34+) requirements
 * for implicit broadcast receivers.
 */
class WidgetActionReceiver : BroadcastReceiver() {

    companion object {
        // Package-qualified actions — must match AndroidManifest.xml intent filters
        // and the constants used in TaskWidgetProvider / HabitWidgetProvider.
        const val ACTION_TASK_CLICK  = "com.example.todo_app.TASK_CLICK"
        const val ACTION_HABIT_CLICK = "com.example.todo_app.HABIT_CLICK"
    }

    override fun onReceive(context: Context, intent: Intent) {
        // Always use applicationContext to avoid memory leaks in BroadcastReceivers.
        val ctx = context.applicationContext

        when (intent.action) {
            ACTION_TASK_CLICK -> {
                val catId  = intent.getStringExtra("catId")  ?: return
                val taskId = intent.getStringExtra("taskId") ?: return

                // The URI scheme triggers the Dart background callback registered
                // via HomeWidget.registerInteractivityCallback().
                val uri = Uri.parse("todoapp://task_complete?catId=$catId&taskId=$taskId")
                HomeWidgetBackgroundIntent.getBroadcast(ctx, uri).send()
            }

            ACTION_HABIT_CLICK -> {
                val groupId = intent.getStringExtra("groupId") ?: return
                val habitId = intent.getStringExtra("habitId") ?: return
                val status  = intent.getStringExtra("status")  ?: return

                val uri = Uri.parse(
                    "todoapp://habit_update?groupId=$groupId&habitId=$habitId&status=$status"
                )
                HomeWidgetBackgroundIntent.getBroadcast(ctx, uri).send()
            }
            // Other actions (e.g., APPWIDGET_UPDATE) are handled by the providers directly.
        }
    }
}
