// main.dart
// ===========================================================================
// This file shows ONLY the widget-sync additions you need to integrate into
// your existing main.dart.  Merge these pieces into your current file.
//
// STRUCTURE OF THIS FILE
// ──────────────────────
// 1. Top-level background callback  ← @pragma required, must be top-level
// 2. WidgetSyncService              ← App→Widget push (call after every mutation)
// 3. main() wiring                  ← HomeWidget.registerInteractivityCallback
// 4. Usage examples                 ← Drop into your existing repo/bloc/controller
// ===========================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

// ---------------------------------------------------------------------------
// 1. BACKGROUND ISOLATE CALLBACK  (Widget → App)
// ---------------------------------------------------------------------------
// RULES:
//   • Must be a TOP-LEVEL function (not a static method, not a closure).
//   • Must be annotated with @pragma('vm:entry-point') — without this the
//     Dart tree-shaker removes it in release builds and the isolate never wakes.
//   • The URI scheme / host / query params must match what WidgetActionReceiver
//     constructs in Kotlin.
//
// This function runs in a BACKGROUND isolate — you cannot call setState() or
// touch BuildContext here.  Use your data layer (Isar/Hive/SQLite) directly.

@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null) return;

  // Ensure Flutter engine bindings are ready in the background isolate.
  WidgetsFlutterBinding.ensureInitialized();

  // ── Initialize your data layer here ──────────────────────────────────────
  // Example: await Isar.open([...]) or await Hive.initFlutter()
  // Replace these stubs with your real repository calls.

  switch (uri.host) {
    // todoapp://task_complete?catId=xxx&taskId=yyy
    case 'task_complete':
      final catId  = uri.queryParameters['catId'];
      final taskId = uri.queryParameters['taskId'];
      if (catId == null || taskId == null) return;

      // ── YOUR REPO CALL ─────────────────────────────────────────────────
      // await taskRepository.completeTask(catId: catId, taskId: taskId);
      // ──────────────────────────────────────────────────────────────────

      // After mutating the DB, push fresh data to SharedPrefs and refresh
      // the widget so the completed task disappears immediately.
      // await WidgetSyncService.pushTasksForCategory(catId);
      break;

    // todoapp://habit_update?groupId=xxx&habitId=yyy&status=1
    case 'habit_update':
      final groupId = uri.queryParameters['groupId'];
      final habitId = uri.queryParameters['habitId'];
      final status  = int.tryParse(uri.queryParameters['status'] ?? '');
      if (groupId == null || habitId == null || status == null) return;

      // ── YOUR REPO CALL ─────────────────────────────────────────────────
      // await habitRepository.updateStatus(
      //   groupId: groupId, habitId: habitId, status: status);
      // ──────────────────────────────────────────────────────────────────

      // await WidgetSyncService.pushHabitsForGroup(groupId);
      break;
  }
}

// ---------------------------------------------------------------------------
// 2. WIDGET SYNC SERVICE  (App → Widget)
// ---------------------------------------------------------------------------
// Call these methods AFTER every mutation in your business logic layer.
// They write to HomeWidget SharedPreferences (the same prefs the Kotlin
// RemoteViewsFactories read) and then trigger a layout refresh.

class WidgetSyncService {

  // ── Constants ─────────────────────────────────────────────────────────────

  // Must match BuildConfig.APPLICATION_ID / package name in AndroidManifest.
  static const _appId = 'com.example.todo_app';

  // ── App → Widget: push all categories ────────────────────────────────────
  /// Serialise the full categories list into SharedPreferences and refresh
  /// every TaskWidget on the home screen.
  ///
  /// [categoriesJson] — pass `jsonEncode(categories.map((c) => c.toJson()).toList())`
  static Future<void> pushCategories(String categoriesJson) async {
    await HomeWidget.saveWidgetData<String>('categories', categoriesJson);
    await HomeWidget.updateWidget(
      androidName: 'TaskWidgetProvider',    // matches android:name in manifest (short class name)
      qualifiedAndroidName: '$_appId.widget.TaskWidgetProvider',
    );
  }

  /// Convenience wrapper — pass your category model list directly.
  /// Requires a `toJson()` method or equivalent on your model.
  static Future<void> pushCategoryModels(List<Map<String, dynamic>> categories) async {
    // ignore: avoid_dynamic_calls
    final json = _encodeList(categories);
    await pushCategories(json);
  }

  // ── App → Widget: push all habit groups ───────────────────────────────────
  /// Serialise the full habit-groups list and refresh every HabitWidget.
  static Future<void> pushHabitGroups(String habitGroupsJson) async {
    await HomeWidget.saveWidgetData<String>('habitGroups', habitGroupsJson);
    await HomeWidget.updateWidget(
      androidName: 'HabitWidgetProvider',
      qualifiedAndroidName: '$_appId.widget.HabitWidgetProvider',
    );
  }

  static Future<void> pushHabitGroupModels(List<Map<String, dynamic>> groups) async {
    final json = _encodeList(groups);
    await pushHabitGroups(json);
  }

  // ── Refresh both widget types (e.g., on app resume) ──────────────────────
  /// Forces a data-changed notification on all widgets without rewriting prefs.
  /// Use in AppLifecycleState.resumed to sync in-app edits that happened while
  /// the app was in the foreground (widgets don't update while app is active).
  static Future<void> refreshAll() async {
    await Future.wait([
      HomeWidget.updateWidget(
        androidName: 'TaskWidgetProvider',
        qualifiedAndroidName: '$_appId.widget.TaskWidgetProvider',
      ),
      HomeWidget.updateWidget(
        androidName: 'HabitWidgetProvider',
        qualifiedAndroidName: '$_appId.widget.HabitWidgetProvider',
      ),
    ]);
  }

  // ── Internal helpers ──────────────────────────────────────────────────────
  static String _encodeList(List<Map<String, dynamic>> list) {
    // Minimal JSON encoder — replace with dart:convert jsonEncode in practice.
    final buffer = StringBuffer('[');
    for (var i = 0; i < list.length; i++) {
      if (i > 0) buffer.write(',');
      buffer.write(_encodeMap(list[i]));
    }
    buffer.write(']');
    return buffer.toString();
  }

  static String _encodeMap(Map<String, dynamic> map) {
    // For production use jsonEncode() from dart:convert — this is illustrative.
    // ignore: unnecessary_string_escapes
    return '{${map.entries.map((e) => '"${e.key}":${_encodeValue(e.value)}').join(',')}}';
  }

  static String _encodeValue(dynamic v) {
    if (v == null)         return 'null';
    if (v is bool)         return v.toString();
    if (v is num)          return v.toString();
    if (v is String)       return '"${v.replaceAll('"', '\\"')}"';
    if (v is List)         return '[${v.map(_encodeValue).join(',')}]';
    if (v is Map)          return _encodeMap(v.cast<String, dynamic>());
    return '"$v"';
  }
}

// ---------------------------------------------------------------------------
// 3. main() — REGISTER THE BACKGROUND CALLBACK
// ---------------------------------------------------------------------------
// This is the MOST CRITICAL piece.  Without registerInteractivityCallback the
// background isolate never wakes and Widget→App sync is permanently broken.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Register the top-level callback BEFORE runApp().
  // The string name must exactly match the function name.
  await HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);

  // Set the app group ID if you also target iOS (no-op on Android).
  // await HomeWidget.setAppGroupId('group.com.example.todo_app');

  runApp(const MyApp());
}

// ---------------------------------------------------------------------------
// 4. APP LIFECYCLE BRIDGE  (resume sync)
// ---------------------------------------------------------------------------
// Wrap your top-level widget with this mixin to push fresh data every time
// the user returns to the app after editing something in a widget.

mixin WidgetSyncMixin<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-push data when the app comes back to the foreground.
      // The widget may have changed state (via background callback) while the
      // app was open, so we need to sync both directions.
      _onAppResumed();
    }
  }

  /// Override in your State class to push fresh data to the widget.
  /// Example:
  ///   @override
  ///   Future<void> _onAppResumed() async {
  ///     final cats = await taskRepository.getAll();
  ///     await WidgetSyncService.pushCategoryModels(
  ///         cats.map((c) => c.toJson()).toList());
  ///   }
  Future<void> _onAppResumed() async {
    await WidgetSyncService.refreshAll();
  }
}

// ---------------------------------------------------------------------------
// 5. USAGE EXAMPLES  (drop into your existing repository / bloc / controller)
// ---------------------------------------------------------------------------
//
// ── After adding a task ───────────────────────────────────────────────────
//
//   Future<void> addTask(String catId, Task task) async {
//     await _db.tasks.insert(task);
//     final updated = await _db.categories.getAll();
//     await WidgetSyncService.pushCategoryModels(
//         updated.map((c) => c.toJson()).toList());
//   }
//
// ── After completing a task (also called from background isolate) ─────────
//
//   Future<void> completeTask({required String catId, required String taskId}) async {
//     await _db.tasks.markComplete(taskId);
//     final updated = await _db.categories.getAll();
//     await WidgetSyncService.pushCategoryModels(
//         updated.map((c) => c.toJson()).toList());
//   }
//
// ── After deleting a category ─────────────────────────────────────────────
//   (HabitWidgetProvider will auto-detect the deletion and show widget_deleted
//    layout on next APPWIDGET_UPDATE.  Push the new list to trigger that update.)
//
//   Future<void> deleteCategory(String catId) async {
//     await _db.categories.delete(catId);
//     final updated = await _db.categories.getAll();
//     await WidgetSyncService.pushCategoryModels(
//         updated.map((c) => c.toJson()).toList());
//   }
//
// ── After updating a habit status ────────────────────────────────────────
//
//   Future<void> updateHabitStatus({
//     required String groupId,
//     required String habitId,
//     required int status,
//   }) async {
//     await _db.habits.updateStatus(habitId: habitId, status: status);
//     final updated = await _db.habitGroups.getAll();
//     await WidgetSyncService.pushHabitGroupModels(
//         updated.map((g) => g.toJson()).toList());
//   }

// ---------------------------------------------------------------------------
// Placeholder app widget — replace with your real MaterialApp.
// ---------------------------------------------------------------------------

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(body: Center(child: Text('Todo App'))),
    );
  }
}
