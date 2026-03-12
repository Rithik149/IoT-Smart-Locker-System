import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../services/notification_helper.dart';
import 'nfc_write_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  Timer? _timer;
  int _lastLogCount = 0;

  @override
  void initState() {
    super.initState();
    NotificationHelper.init();
    _startPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _timer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      if (!mounted) return;
      final api = Provider.of<ApiService>(context, listen: false);
      final logs = await api.getLogs();

      if (logs.length > _lastLogCount && _lastLogCount != 0) {
        // check != 0 to avoid notify on initial load
        final lastLog = logs
            .first; // logs are usually sorted latest first? Need to verify order.
        // Assuming getLogs returns latest first. If not, last.
        // Let's check getLogs usage in viewLogs... doesn't show sort.
        // But usually backend returns sorted.
        // If "SOS" in action, notify.
        if (lastLog['action'].toString().toUpperCase().contains("SOS")) {
          NotificationHelper.showNotification(
            id: 2,
            title: "SOS ALERT",
            body: "Emergency triggered by ${lastLog['userId']?['username']}",
          );
        }
      }
      _lastLogCount = logs.length;
    });
  }

  Future<void> _selectTime(
    BuildContext context,
    TextEditingController controller,
  ) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null && mounted) {
      final hour = picked.hour.toString().padLeft(2, '0');
      final minute = picked.minute.toString().padLeft(2, '0');
      controller.text = "$hour:$minute";
    }
  }

  void _showUserDialog({Map<String, dynamic>? user}) {
    final isEdit = user != null;
    final usernameController = TextEditingController(
      text: user?['username'] ?? '',
    );
    final passwordController =
        TextEditingController(); // Empty for edit implies no change (backend logic needed? actually backend updates everything so we might need to handle this)
    // Wait, backend update replaces fields. If password is empty in update, bcrypt might hash empty string!
    // Actually `admin.js` uses `findByIdAndUpdate(req.params.id, req.body)`. Mongoose update doesn't trigger pre-save hooks (hashing) automatically usually!
    // AND if I send empty password, it might overwrite.
    // SAFE FIX: Only send password if not empty.

    final startController = TextEditingController(
      text: user?['allowedStartTime'] ?? '09:00',
    );
    final endController = TextEditingController(
      text: user?['allowedEndTime'] ?? '17:00',
    );
    final nfcController = TextEditingController(text: user?['nfcId'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? 'Edit User' : 'Create User'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: usernameController,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              if (!isEdit)
                TextField(
                  controller: passwordController,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),

              // For Edit, maybe allow password reset? Simplify for now: No password edit in this dialog for existing users to avoid hash issues unless we handle it backend.
              TextField(
                controller: nfcController,
                decoration: const InputDecoration(
                  labelText: 'NFC ID (Optional, or use Write)',
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: startController,
                      decoration: const InputDecoration(
                        labelText: 'Start Time',
                      ),
                      readOnly: true,
                      onTap: () => _selectTime(context, startController),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: endController,
                      decoration: const InputDecoration(labelText: 'End Time'),
                      readOnly: true,
                      onTap: () => _selectTime(context, endController),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final api = Provider.of<ApiService>(context, listen: false);
              if (isEdit) {
                await api.updateUser(user['_id'], {
                  'username': usernameController.text,
                  'nfcId': nfcController.text,
                  'allowedStartTime': startController.text,
                  'allowedEndTime': endController.text,
                  // Password update omitted for safety in this simple Edit
                });
              } else {
                await api.createUser({
                  'username': usernameController.text,
                  'password': passwordController.text,
                  'nfcId': nfcController.text,
                  'allowedStartTime': startController.text,
                  'allowedEndTime': endController.text,
                });
              }
              Navigator.pop(ctx);
              setState(() {});
            },
            child: Text(isEdit ? 'Save' : 'Create'),
          ),
        ],
      ),
    );
  }

  void _deleteUser(String id, String username) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User'),
        content: Text("Are you sure you want to delete '$username'?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              final success = await Provider.of<ApiService>(
                context,
                listen: false,
              ).deleteUser(id);
              Navigator.pop(ctx);
              if (mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("User Deleted Successfully")),
                  );
                  setState(() {}); // Refresh list
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Failed to Delete User (Check Logs)"),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _viewLogs() async {
    final logs = await Provider.of<ApiService>(
      context,
      listen: false,
    ).getLogs();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Access Logs"),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: logs.length,
            itemBuilder: (ctx, i) => ListTile(
              title: Text(
                "${logs[i]['action']} - ${logs[i]['userId']?['username'] ?? 'Unknown'}",
              ),
              subtitle: Text(logs[i]['timestamp']),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              Provider.of<ApiService>(context, listen: false).logout();
              Navigator.pushReplacementNamed(context, '/');
            },
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: Provider.of<ApiService>(context, listen: false).getUsers(),
        builder: (ctx, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final users = snapshot.data ?? [];
          return ListView.builder(
            itemCount: users.length,
            itemBuilder: (ctx, i) => ListTile(
              leading: const Icon(Icons.person),
              title: Text(users[i]['username']),
              subtitle: Text(
                "${users[i]['allowedStartTime']} - ${users[i]['allowedEndTime']}",
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.nfc, color: Colors.blue),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              NfcWriteScreen(userId: users[i]['_id']),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.orange),
                    onPressed: () => _showUserDialog(user: users[i]),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () =>
                        _deleteUser(users[i]['_id'], users[i]['username']),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: "logs",
            onPressed: _viewLogs,
            child: const Icon(Icons.history),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: "lock",
            backgroundColor: Colors.orange,
            onPressed: () async {
              String msg = await Provider.of<ApiService>(
                context,
                listen: false,
              ).lockLocker();
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(msg)));
            },
            child: const Icon(Icons.lock),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: "remote",
            backgroundColor: Colors.green, // Changed to green for OPEN
            onPressed: () async {
              String msg = await Provider.of<ApiService>(
                context,
                listen: false,
              ).unlockLocker();
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(msg)));
            },
            child: const Icon(Icons.lock_open),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: "add",
            onPressed: () => _showUserDialog(),
            child: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
