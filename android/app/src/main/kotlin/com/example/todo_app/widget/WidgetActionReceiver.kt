package com.example.todo_app.widget
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "TASK_CLICK") {
            val catId = intent.getStringExtra("catId")
            val taskId = intent.getStringExtra("taskId")
            if (catId != null && taskId != null) {
                val uri = Uri.parse("todoapp://task_complete?catId=$catId&taskId=$taskId")
                val backgroundIntent = HomeWidgetBackgroundIntent.getBroadcast(context, uri)
                backgroundIntent.send()
            }
        } else if (intent.action == "HABIT_CLICK") {
            val groupId = intent.getStringExtra("groupId")
            val habitId = intent.getStringExtra("habitId")
            val status = intent.getStringExtra("status")
            if (groupId != null && habitId != null && status != null) {
                val uri = Uri.parse("todoapp://habit_update?groupId=$groupId&habitId=$habitId&status=$status")
                val backgroundIntent = HomeWidgetBackgroundIntent.getBroadcast(context, uri)
                backgroundIntent.send()
            }
        }
    }
}
