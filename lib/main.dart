import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:home_widget/home_widget.dart';

@pragma('vm:entry-point')
Future<void> widgetBackgroundCallback(Uri? uri) async {
  if (uri == null) return;
  
  if (uri.scheme == 'todoapp') {
    final host = uri.host;
    final queryParams = uri.queryParameters;
    
    final prefs = await SharedPreferences.getInstance();
    
    if (host == 'task_complete') {
      final categoryId = queryParams['categoryId'];
      final taskId = queryParams['taskId'];
      if (categoryId != null && taskId != null) {
        final catString = prefs.getString('categories');
        if (catString != null) {
          final List decoded = jsonDecode(catString);
          List<Category> categories = decoded.map((c) => Category.fromJson(c)).toList();
          
          try {
            final cat = categories.firstWhere((c) => c.id == categoryId);
            final task = cat.tasks.firstWhere((t) => t.id == taskId);
            task.isCompleted = !task.isCompleted;
            prefs.setString('categories', jsonEncode(categories.map((c) => c.toJson()).toList()));
            
            await WidgetSyncService.pushCategories(
              jsonEncode(categories.map((c) => c.toJson()).toList()),
            );
          } catch(e) {}
        }
      }
    } else if (host == 'habit_update') {
      final groupId = queryParams['groupId'];
      final habitId = queryParams['habitId'];
      final action = queryParams['action'];
      
      if (groupId != null && habitId != null && action != null) {
        final habitsString = prefs.getString('habitGroups');
        if (habitsString != null) {
          final List decoded = jsonDecode(habitsString);
          List<HabitGroup> habitGroups = decoded.map((g) => HabitGroup.fromJson(g)).toList();
          
          try {
            final group = habitGroups.firstWhere((g) => g.id == groupId);
            final habit = group.habits.firstWhere((h) => h.id == habitId);
            
            final today = DateTime.now();
            final dateStr = DateFormat('yyyy-MM-dd').format(today);
            
            if (action == 'tick') {
              habit.statuses[dateStr] = HabitStatus.completed;
            } else if (action == 'cross') {
              habit.statuses[dateStr] = HabitStatus.incomplete;
            }
            
            prefs.setString('habitGroups', jsonEncode(habitGroups.map((g) => g.toJson()).toList()));
            
            await WidgetSyncService.pushHabitGroups(
              jsonEncode(habitGroups.map((g) => g.toJson()).toList()),
            );
          } catch(e) {}
        }
      }
    }
  }
}

class WidgetSyncService {
  static const _appId = 'com.example.todo_app';

  static Future<void> pushCategories(String categoriesJson) async {
    await HomeWidget.saveWidgetData<String>('categories', categoriesJson);
    await HomeWidget.updateWidget(
      androidName: 'TaskWidgetProvider',
      qualifiedAndroidName: '$_appId.widget.TaskWidgetProvider',
    );
  }

  static Future<void> pushHabitGroups(String habitGroupsJson) async {
    await HomeWidget.saveWidgetData<String>('habitGroups', habitGroupsJson);
    await HomeWidget.updateWidget(
      androidName: 'HabitWidgetProvider',
      qualifiedAndroidName: '$_appId.widget.HabitWidgetProvider',
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await HomeWidget.registerInteractivityCallback(widgetBackgroundCallback);
  HomeWidget.setAppGroupId('YOUR_GROUP_ID');
  runApp(
    ChangeNotifierProvider(
      create: (context) => TodoProvider(),
      child: const TodoApp(),
    ),
  );
}

class TodoApp extends StatelessWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Modern Todo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
        fontFamily: 'Roboto',
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        fontFamily: 'Roboto',
      ),
      themeMode: ThemeMode.system,
      home: const MainScreen(),
    );
  }
}

// Data Models
class Task {
  String id;
  String title;
  bool isCompleted;
  DateTime? scheduledDate;

  Task({
    required this.id,
    required this.title,
    this.isCompleted = false,
    this.scheduledDate,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
    'scheduledDate': scheduledDate?.toIso8601String(),
  };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'],
    title: json['title'],
    isCompleted: json['isCompleted'] ?? false,
    scheduledDate: json['scheduledDate'] != null ? DateTime.parse(json['scheduledDate']) : null,
  );
}

class Category {
  String id;
  String name;
  List<Task> tasks;

  Category({required this.id, required this.name, required this.tasks});

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tasks': tasks.map((t) => t.toJson()).toList(),
  };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'],
    name: json['name'],
    tasks: (json['tasks'] as List).map((t) => Task.fromJson(t)).toList(),
  );
}

enum HabitStatus { unmarked, completed, incomplete }

class Habit {
  String id;
  String title;
  Map<String, HabitStatus> statuses;

  Habit({required this.id, required this.title, Map<String, HabitStatus>? statuses})
      : statuses = statuses ?? {};

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'statuses': statuses.map((key, value) => MapEntry(key, value.index)),
  };

  factory Habit.fromJson(Map<String, dynamic> json) => Habit(
    id: json['id'],
    title: json['title'],
    statuses: (json['statuses'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, HabitStatus.values[v as int]),
        ) ?? {},
  );

  HabitStatus getStatus(DateTime date) {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    if (statuses.containsKey(dateStr)) {
      return statuses[dateStr]!;
    }
    final today = DateTime.now();
    final dateOnly = DateTime(date.year, date.month, date.day);
    final todayOnly = DateTime(today.year, today.month, today.day);
    if (dateOnly.isBefore(todayOnly)) {
      return HabitStatus.incomplete;
    }
    return HabitStatus.unmarked;
  }
}

class HabitGroup {
  String id;
  String name;
  DateTime startDate;
  DateTime endDate;
  List<Habit> habits;
  bool hasShownCongrats;

  HabitGroup({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.habits,
    this.hasShownCongrats = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'habits': habits.map((h) => h.toJson()).toList(),
    'hasShownCongrats': hasShownCongrats,
  };

  factory HabitGroup.fromJson(Map<String, dynamic> json) => HabitGroup(
    id: json['id'],
    name: json['name'],
    startDate: DateTime.parse(json['startDate']),
    endDate: DateTime.parse(json['endDate']),
    habits: (json['habits'] as List).map((h) => Habit.fromJson(h)).toList(),
    hasShownCongrats: json['hasShownCongrats'] ?? false,
  );
}

// State Management
class TodoProvider extends ChangeNotifier {
  List<Category> categories = [];
  List<Task> scheduledTasks = [];
  List<HabitGroup> habitGroups = [];
  final Uuid uuid = const Uuid();
  SharedPreferences? _prefs;

  TodoProvider() {
    _initPrefs();
  }

  Future<void> _initPrefs() async {
    _prefs = await SharedPreferences.getInstance();
    _loadData();
  }

  void _loadData() {
    final catString = _prefs?.getString('categories');
    final schedString = _prefs?.getString('scheduledTasks');
    final habitsString = _prefs?.getString('habitGroups');

    if (catString != null) {
      final List decoded = jsonDecode(catString);
      categories = decoded.map((c) => Category.fromJson(c)).toList();
    } else {
      categories = [
        Category(id: uuid.v4(), name: 'Personal', tasks: []),
        Category(id: uuid.v4(), name: 'Work', tasks: []),
      ];
    }

    if (schedString != null) {
      final List decoded = jsonDecode(schedString);
      scheduledTasks = decoded.map((t) => Task.fromJson(t)).toList();
    }
    
    if (habitsString != null) {
      final List decoded = jsonDecode(habitsString);
      habitGroups = decoded.map((g) => HabitGroup.fromJson(g)).toList();
    }
    
    notifyListeners();
  }

  void _saveData() {
    final categoriesJson = jsonEncode(categories.map((c) => c.toJson()).toList());
    final habitGroupsJson = jsonEncode(habitGroups.map((g) => g.toJson()).toList());

    _prefs?.setString('categories', categoriesJson);
    _prefs?.setString('scheduledTasks', jsonEncode(scheduledTasks.map((t) => t.toJson()).toList()));
    _prefs?.setString('habitGroups', habitGroupsJson);
    
    unawaited(WidgetSyncService.pushCategories(categoriesJson));
    unawaited(WidgetSyncService.pushHabitGroups(habitGroupsJson));
  }

  void addCategory(String name) {
    categories.add(Category(id: uuid.v4(), name: name, tasks: []));
    _saveData();
    notifyListeners();
  }

  void removeCategory(String id) {
    categories.removeWhere((c) => c.id == id);
    _saveData();
    notifyListeners();
  }

  void addTaskToCategory(String categoryId, String title) {
    final cat = categories.firstWhere((c) => c.id == categoryId, orElse: () => categories.first);
    cat.tasks.add(Task(id: uuid.v4(), title: title));
    _saveData();
    notifyListeners();
  }

  void removeTaskFromCategory(String categoryId, String taskId) {
    final cat = categories.firstWhere((c) => c.id == categoryId);
    cat.tasks.removeWhere((t) => t.id == taskId);
    _saveData();
    notifyListeners();
  }

  void toggleTaskCompletion(String categoryId, String taskId) {
    final cat = categories.firstWhere((c) => c.id == categoryId);
    final task = cat.tasks.firstWhere((t) => t.id == taskId);
    task.isCompleted = !task.isCompleted;
    
    if (task.isCompleted) {
      Future.delayed(const Duration(seconds: 4), () {
        try {
          final currentCat = categories.firstWhere((c) => c.id == categoryId);
          final currentTask = currentCat.tasks.firstWhere((t) => t.id == taskId);
          if (currentTask.isCompleted) {
            removeTaskFromCategory(categoryId, taskId);
          }
        } catch (e) {
          // Ignore if task/category was already manually deleted
        }
      });
    }
    
    _saveData();
    notifyListeners();
  }

  void addScheduledTask(String title, DateTime date) {
    scheduledTasks.add(Task(id: uuid.v4(), title: title, scheduledDate: date));
    _saveData();
    notifyListeners();
  }

  void removeScheduledTask(String taskId) {
    scheduledTasks.removeWhere((t) => t.id == taskId);
    _saveData();
    notifyListeners();
  }

  void toggleScheduledTaskCompletion(String taskId) {
    final task = scheduledTasks.firstWhere((t) => t.id == taskId);
    task.isCompleted = !task.isCompleted;
    
    if (task.isCompleted) {
      Future.delayed(const Duration(seconds: 4), () {
        try {
          final currentTask = scheduledTasks.firstWhere((t) => t.id == taskId);
          if (currentTask.isCompleted) {
            removeScheduledTask(taskId);
          }
        } catch (e) {
          // Ignore if already deleted
        }
      });
    }
    
    _saveData();
    notifyListeners();
  }

  List<Task> getTasksForDay(DateTime day) {
    return scheduledTasks.where((task) {
      if (task.scheduledDate == null) return false;
      return isSameDay(task.scheduledDate, day);
    }).toList();
  }

  // --- Habit Management Methods ---

  void addHabitGroup(String name, DateTime start, DateTime end, List<String> habitNames) {
    final habits = habitNames.map((n) => Habit(id: uuid.v4(), title: n)).toList();
    habitGroups.add(HabitGroup(
      id: uuid.v4(),
      name: name,
      startDate: start,
      endDate: end,
      habits: habits,
    ));
    _saveData();
    notifyListeners();
  }

  void removeHabitGroup(String groupId) {
    habitGroups.removeWhere((g) => g.id == groupId);
    _saveData();
    notifyListeners();
  }

  void addHabitToGroup(String groupId, String title) {
    final group = habitGroups.firstWhere((g) => g.id == groupId);
    group.habits.add(Habit(id: uuid.v4(), title: title));
    _saveData();
    notifyListeners();
  }
  
  void removeHabitFromGroup(String groupId, String habitId) {
    final group = habitGroups.firstWhere((g) => g.id == groupId);
    group.habits.removeWhere((h) => h.id == habitId);
    _saveData();
    notifyListeners();
  }

  void updateHabitStatus(String groupId, String habitId, DateTime date, HabitStatus status) {
    final group = habitGroups.firstWhere((g) => g.id == groupId);
    final habit = group.habits.firstWhere((h) => h.id == habitId);
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    habit.statuses[dateStr] = status;
    _saveData();
    notifyListeners();
  }

  void markCongratsShown(String groupId) {
    final group = habitGroups.firstWhere((g) => g.id == groupId);
    group.hasShownCongrats = true;
    _saveData();
    notifyListeners();
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  final List<Widget> _pages = const [
    CategoriesScreen(),
    CalendarScreen(),
    HabitsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _pages[_currentIndex],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt_rounded),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Calendar',
          ),
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined),
            selectedIcon: Icon(Icons.track_changes_rounded),
            label: 'Daily Goals',
          ),
        ],
      ),
    );
  }
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  void _showAddCategoryDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Category'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Category Name',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                context.read<TodoProvider>().addCategory(controller.text.trim());
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TodoProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Categories', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Category',
            onPressed: () => _showAddCategoryDialog(context),
          )
        ],
      ),
      body: provider.categories.isEmpty
          ? const Center(child: Text('No categories yet. Add one!'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: provider.categories.length,
              itemBuilder: (context, index) {
                final category = provider.categories[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: ExpansionTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    title: Text(
                      category.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    subtitle: Text('${category.tasks.length} tasks'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      onPressed: () => provider.removeCategory(category.id),
                    ),
                    children: [
                      ...category.tasks.map((task) => ListTile(
                        leading: Checkbox(
                          value: task.isCompleted,
                          onChanged: (_) => provider.toggleTaskCompletion(category.id, task.id),
                        ),
                        title: Text(
                          task.title,
                          style: TextStyle(
                            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                            color: task.isCompleted ? Colors.grey : null,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => provider.removeTaskFromCategory(category.id, task.id),
                        ),
                      )),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: AddTaskField(
                          onAdd: (title) => provider.addTaskToCategory(category.id, title),
                        ),
                      )
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class AddTaskField extends StatefulWidget {
  final Function(String) onAdd;
  const AddTaskField({super.key, required this.onAdd});

  @override
  State<AddTaskField> createState() => _AddTaskFieldState();
}

class _AddTaskFieldState extends State<AddTaskField> {
  final _controller = TextEditingController();

  void _submit() {
    if (_controller.text.trim().isNotEmpty) {
      widget.onAdd(_controller.text.trim());
      _controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            decoration: InputDecoration(
              hintText: 'Add a new task...',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          icon: const Icon(Icons.add),
          onPressed: _submit,
        )
      ],
    );
  }
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  initState() {
    super.initState();
    _selectedDay = _focusedDay;
  }

  void _showAddScheduledTaskDialog() {
    if (_selectedDay == null) return;

    final controller = TextEditingController();
    TimeOfDay selectedTime = TimeOfDay.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateBuilder) {
          return AlertDialog(
            title: Text('Add Task for ${DateFormat.yMd().format(_selectedDay!)}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  decoration: const InputDecoration(
                    hintText: 'Task Title',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Icon(Icons.access_time),
                    const SizedBox(width: 8),
                    Text('Time: ${selectedTime.format(context)}'),
                    const Spacer(),
                    TextButton(
                      child: const Text('Change'),
                      onPressed: () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: selectedTime,
                        );
                        if (time != null) {
                          setStateBuilder(() => selectedTime = time);
                        }
                      },
                    )
                  ],
                )
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (controller.text.trim().isNotEmpty) {
                    final dateTime = DateTime(
                      _selectedDay!.year,
                      _selectedDay!.month,
                      _selectedDay!.day,
                      selectedTime.hour,
                      selectedTime.minute,
                    );
                    context.read<TodoProvider>().addScheduledTask(controller.text.trim(), dateTime);
                    Navigator.pop(context);
                  }
                },
                child: const Text('Add'),
              ),
            ],
          );
        }
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TodoProvider>();
    final selectedDayTasks = _selectedDay != null ? provider.getTasksForDay(_selectedDay!) : <Task>[];
    selectedDayTasks.sort((a, b) => a.scheduledDate!.compareTo(b.scheduledDate!));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar Schedule', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          TableCalendar(
            firstDay: DateTime.now().subtract(const Duration(days: 365)),
            lastDay: DateTime.now().add(const Duration(days: 365)),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onFormatChanged: (format) {
              if (_calendarFormat != format) {
                setState(() => _calendarFormat = format);
              }
            },
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
            },
            eventLoader: (day) => provider.getTasksForDay(day),
            calendarStyle: CalendarStyle(
              todayDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withOpacity(0.5),
                shape: BoxShape.circle,
              ),
              selectedDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
              markerDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: selectedDayTasks.isEmpty
                ? const Center(child: Text('No tasks scheduled for this day.'))
                : ListView.builder(
                    itemCount: selectedDayTasks.length,
                    itemBuilder: (context, index) {
                      final task = selectedDayTasks[index];
                      final timeString = DateFormat.jm().format(task.scheduledDate!);
                      return ListTile(
                        leading: Checkbox(
                          value: task.isCompleted,
                          onChanged: (_) => provider.toggleScheduledTaskCompletion(task.id),
                        ),
                        title: Text(
                          task.title,
                          style: TextStyle(
                            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                            color: task.isCompleted ? Colors.grey : null,
                          ),
                        ),
                        subtitle: Row(
                          children: [
                            const Icon(Icons.schedule, size: 14, color: Colors.grey),
                            const SizedBox(width: 4),
                            Text(timeString, style: const TextStyle(color: Colors.grey)),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () => provider.removeScheduledTask(task.id),
                        ),
                      );
                    },
                  ),
          )
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddScheduledTaskDialog,
        icon: const Icon(Icons.add),
        label: const Text('Schedule Task'),
      ),
    );
  }
}

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  void _showAddHabitGroupDialog(BuildContext context) {
    final nameController = TextEditingController();
    DateTime? startDate;
    DateTime? endDate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateBuilder) {
          return AlertDialog(
            title: const Text('New Habit Group'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      hintText: 'Group Name',
                      border: OutlineInputBorder(),
                    ),
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: Colors.grey.shade400),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    title: Text(startDate == null ? 'Select Start Date' : DateFormat('yyyy-MM-dd').format(startDate!)),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      final date = await showDatePicker(
                        context: context,
                        initialDate: startDate != null && startDate!.isAfter(today) ? startDate! : today,
                        firstDate: today,
                        lastDate: DateTime(2100),
                      );
                      if (date != null) {
                        setStateBuilder(() {
                           startDate = date;
                           if (endDate != null && endDate!.isBefore(startDate!)) {
                              endDate = startDate;
                           }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: Colors.grey.shade400),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    title: Text(endDate == null ? 'Select End Date' : DateFormat('yyyy-MM-dd').format(endDate!)),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final now = DateTime.now();
                      final today = DateTime(now.year, now.month, now.day);
                      final minDate = startDate ?? today;
                      final date = await showDatePicker(
                        context: context,
                        initialDate: endDate != null && !endDate!.isBefore(minDate) ? endDate! : minDate,
                        firstDate: minDate,
                        lastDate: DateTime(2100),
                      );
                      if (date != null) setStateBuilder(() => endDate = date);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (nameController.text.trim().isNotEmpty && startDate != null && endDate != null) {
                    context.read<TodoProvider>().addHabitGroup(nameController.text.trim(), startDate!, endDate!, []);
                    Navigator.pop(context);
                  }
                },
                child: const Text('Add'),
              ),
            ],
          );
        }
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TodoProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Habit Tracker', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Add Habit Group',
            onPressed: () => _showAddHabitGroupDialog(context),
          )
        ],
      ),
      body: provider.habitGroups.isEmpty
          ? const Center(child: Text('No habit groups yet. Add one!'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: provider.habitGroups.length,
              itemBuilder: (context, index) {
                final group = provider.habitGroups[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    title: Text(
                      group.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    subtitle: Text('Duration: ${DateFormat('MMM d').format(group.startDate)} - ${DateFormat('MMM d').format(group.endDate)} | Tasks: ${group.habits.length}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      onPressed: () => provider.removeHabitGroup(group.id),
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => HabitGroupDetailScreen(groupId: group.id)),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}

class HabitGroupDetailScreen extends StatefulWidget {
  final String groupId;
  const HabitGroupDetailScreen({super.key, required this.groupId});

  @override
  State<HabitGroupDetailScreen> createState() => _HabitGroupDetailScreenState();
}

class _HabitGroupDetailScreenState extends State<HabitGroupDetailScreen> {
  late DateTime _selectedDate;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final provider = context.read<TodoProvider>();
      final groupIndex = provider.habitGroups.indexWhere((g) => g.id == widget.groupId);
      if (groupIndex != -1) {
        final group = provider.habitGroups[groupIndex];
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final start = DateTime(group.startDate.year, group.startDate.month, group.startDate.day);
        final end = DateTime(group.endDate.year, group.endDate.month, group.endDate.day);

        if (today.isBefore(start)) {
          _selectedDate = start;
        } else if (today.isAfter(end)) {
          _selectedDate = end;
        } else {
          _selectedDate = today;
        }
      } else {
        _selectedDate = DateTime.now();
      }
      _initialized = true;
    }
  }

  void _showAddHabitsDialog(TodoProvider provider, HabitGroup group) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            void submit() {
              if (controller.text.trim().isNotEmpty) {
                provider.addHabitToGroup(group.id, controller.text.trim());
                controller.clear();
                setStateBuilder((){});
              }
            }

            return AlertDialog(
              title: const Text('Add Habits'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      hintText: 'Habit Title',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.add_circle, color: Colors.indigo),
                        onPressed: submit,
                      ),
                    ),
                    onSubmitted: (val) => submit(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Habits added:'),
                  ...group.habits.map((h) => ListTile(title: Text(h.title))),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            );
          }
        );
      }
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TodoProvider>();
    final groupIndex = provider.habitGroups.indexWhere((g) => g.id == widget.groupId);
    if (groupIndex == -1) return const Scaffold(body: Center(child: Text('Group deleted')));
    final group = provider.habitGroups[groupIndex];

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(group.name),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.check_circle_outline), text: 'Daily Check'),
              Tab(icon: Icon(Icons.pie_chart_outline), text: 'Analysis'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildDailyCheck(provider, group),
            GroupAnalysisScreen(group: group),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _showAddHabitsDialog(provider, group),
          child: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _buildDailyCheck(TodoProvider provider, HabitGroup group) {
    if (group.habits.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.track_changes, size: 64, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('No habits in this group yet.', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _showAddHabitsDialog(provider, group),
              icon: const Icon(Icons.add),
              label: const Text('Add Habits'),
            ),
          ],
        ),
      );
    }

    final dateString = DateFormat('EEE, MMM d, yyyy').format(_selectedDate);
    final groupStart = DateTime(group.startDate.year, group.startDate.month, group.startDate.day);
    final groupEnd = DateTime(group.endDate.year, group.endDate.month, group.endDate.day);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: _selectedDate.isAfter(groupStart)
                  ? () => setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 1)))
                  : null,
              ),
              Text(dateString, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: _selectedDate.isBefore(groupEnd)
                  ? () => setState(() => _selectedDate = _selectedDate.add(const Duration(days: 1)))
                  : null,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: group.habits.length,
            itemBuilder: (context, index) {
              final habit = group.habits[index];
              final status = habit.getStatus(_selectedDate);

              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              final isFuture = _selectedDate.isAfter(today);

              return ListTile(
                title: Text(habit.title, style: TextStyle(color: isFuture ? Colors.grey : Colors.black87)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.check_circle,
                        color: isFuture ? Colors.grey.shade200 : (status == HabitStatus.completed ? Colors.green : Colors.grey.shade300),
                        size: 32,
                      ),
                      onPressed: isFuture ? null : () {
                        final newStatus = status == HabitStatus.completed ? HabitStatus.unmarked : HabitStatus.completed;
                        provider.updateHabitStatus(group.id, habit.id, _selectedDate, newStatus);
                        ScaffoldMessenger.of(context).clearSnackBars();
                        if (newStatus == HabitStatus.completed) {
                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marked as completed'), duration: Duration(seconds: 1)));

                           if (_selectedDate.isAtSameMomentAs(groupEnd) && !group.hasShownCongrats) {
                              Future.delayed(const Duration(milliseconds: 100), () {
                                 if (!context.mounted) return;
                                 final updatedGroup = context.read<TodoProvider>().habitGroups.firstWhere((g) => g.id == group.id);
                                 bool allDone = true;
                                 for (var h in updatedGroup.habits) {
                                     if (h.getStatus(_selectedDate) != HabitStatus.completed) {
                                         allDone = false;
                                         break;
                                     }
                                 }
                                 if (allDone) {
                                     context.read<TodoProvider>().markCongratsShown(updatedGroup.id);
                                     showDialog(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                           title: const Text('Congratulations! ', style: TextStyle(color: Colors.indigo)),
                                           content: const Text('You have successfully completed all your habits on the final day! Great job!', style: TextStyle(fontSize: 16)),
                                           actions: [
                                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Awesome!'))
                                           ]
                                        )
                                     );
                                 }
                              });
                           }

                        } else {
                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Undo: marked back to neutral'), duration: Duration(seconds: 1)));
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: Icon(
                        Icons.cancel,
                        color: isFuture ? Colors.grey.shade200 : (status == HabitStatus.incomplete ? Colors.redAccent : Colors.grey.shade300),
                        size: 32,
                      ),
                      onPressed: isFuture ? null : () {
                        final newStatus = status == HabitStatus.incomplete ? HabitStatus.unmarked : HabitStatus.incomplete;
                        provider.updateHabitStatus(group.id, habit.id, _selectedDate, newStatus);
                        ScaffoldMessenger.of(context).clearSnackBars();
                        if (newStatus == HabitStatus.incomplete) {
                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marked as incomplete'), duration: Duration(seconds: 1)));
                        } else {
                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Undo: marked back to neutral'), duration: Duration(seconds: 1)));
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class GroupAnalysisScreen extends StatelessWidget {
  final HabitGroup group;
  const GroupAnalysisScreen({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    if (group.habits.isEmpty) {
       return const Center(child: Text('No habits to analyze.'));
    }

    final today = DateTime.now();
    int completedToday = 0;
    for (var h in group.habits) {
      if (h.getStatus(today) == HabitStatus.completed) completedToday++;
    }
    final totalHabits = group.habits.length;

    final start = group.startDate;
    final end = group.endDate.isBefore(today) ? group.endDate : today;
    final int totalDays = end.difference(start).inDays + 1;

    int perfectDays = 0;
    int totalCompletedAllTime = 0;
    int totalPossibleAllTime = totalDays * totalHabits;

    for (int i = 0; i < (totalDays > 0 ? totalDays : 1); i++) {
        final d = start.add(Duration(days: i));
        int compDay = 0;
        for (var h in group.habits) {
           if (h.getStatus(d) == HabitStatus.completed) {
              compDay++;
              totalCompletedAllTime++;
           }
        }
        if (compDay == totalHabits && totalHabits > 0) perfectDays++;
    }

    final consistency = totalPossibleAllTime > 0 ? (totalCompletedAllTime / totalPossibleAllTime) * 100 : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(
              child: Text('Today\'s Progress', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            ),
            const SizedBox(height: 20),
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 120,
                    height: 120,
                    child: CircularProgressIndicator(
                      value: totalHabits > 0 ? completedToday / totalHabits : 0,
                      strokeWidth: 12,
                      backgroundColor: Colors.grey.shade200,
                      color: const Color(0xFF6366F1),
                    ),
                  ),
                  Text('$completedToday/$totalHabits', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                ],
              ),
            ),
            const SizedBox(height: 40),
            Row(
              children: [
                Expanded(child: _buildStatCard('Perfect Days', perfectDays.toString())),
                const SizedBox(width: 16),
                Expanded(child: _buildStatCard('Consistency', '${consistency.toStringAsFixed(1)}%')),
              ],
            ),
            const SizedBox(height: 30),
            const Text('Habit Breakdown', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            const SizedBox(height: 16),
            ...group.habits.map((h) {
               int habitCompleted = 0;
               for (int i = 0; i < (totalDays > 0 ? totalDays : 1); i++) {
                 final d = start.add(Duration(days: i));
                 if (h.getStatus(d) == HabitStatus.completed) habitCompleted++;
               }
               final rate = totalDays > 0 ? habitCompleted / totalDays : 0.0;
               return Container(
                 margin: const EdgeInsets.only(bottom: 12),
                 padding: const EdgeInsets.all(16),
                 decoration: BoxDecoration(
                   color: Colors.white,
                   borderRadius: BorderRadius.circular(20),
                   border: Border.all(color: Colors.black.withOpacity(0.05)),
                 ),
                 child: Row(
                   children: [
                     Expanded(
                       flex: 2,
                       child: Text(h.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                     ),
                     Expanded(
                       flex: 3,
                       child: Row(
                         children: [
                           Expanded(
                             child: LinearProgressIndicator(
                               value: rate,
                               backgroundColor: Colors.grey.shade200,
                               color: const Color(0xFF6366F1),
                               minHeight: 8,
                               borderRadius: BorderRadius.circular(4),
                             ),
                           ),
                           const SizedBox(width: 12),
                           Text('${(rate * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                         ],
                       ),
                     ),
                   ],
                 ),
               );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF6366F1))),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}



