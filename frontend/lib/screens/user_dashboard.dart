import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../services/api_service.dart';
import '../services/notification_helper.dart';

class UserDashboard extends StatefulWidget {
  const UserDashboard({super.key});

  @override
  State<UserDashboard> createState() => _UserDashboardState();
}

class _UserDashboardState extends State<UserDashboard> {
  final _recipientController = TextEditingController();
  final _startTimeController = TextEditingController();
  final _endTimeController = TextEditingController();

  // Exchange Mode: 'swap' or 'give'
  String _exchangeMode = 'swap';

  Timer? _timer;
  int _lastRequestCount = 0;
  String _currentOwner = "Loading...";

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
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (!mounted) return;
      final api = Provider.of<ApiService>(context, listen: false);

      // 1. Poll for Pending Requests
      final requests = await api.getPendingExchanges();
      if (requests.length > _lastRequestCount) {
        NotificationHelper.showNotification(
          id: 1,
          title: "New Time Exchange Request",
          body:
              "You have a new request from ${requests.last['fromUserId']?['username']}",
        );
      }
      _lastRequestCount = requests.length;

      // 2. Poll for Current Owner
      final owner = await api.getLockerStatus();
      if (mounted) {
        setState(() {
          _currentOwner = owner;
        });
      }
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

  void _unlock() async {
    final msg = await Provider.of<ApiService>(
      context,
      listen: false,
    ).unlockLocker();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _lock() async {
    final msg = await Provider.of<ApiService>(
      context,
      listen: false,
    ).lockLocker();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _sos() async {
    final success = await Provider.of<ApiService>(
      context,
      listen: false,
    ).sendSOS("Emergency via App");
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? "SOS Alert Sent!" : "Failed to send SOS"),
          backgroundColor: success ? Colors.red : Colors.grey,
        ),
      );
    }
  }

  void _sendTime() async {
    final user = _recipientController.text;
    final start = _startTimeController.text;
    final end = _endTimeController.text;

    if (user.isEmpty || start.isEmpty || end.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text("Please fill all fields")));
      }
      return;
    }

    final msg = await Provider.of<ApiService>(
      context,
      listen: false,
    ).requestExchange(user, start, end, _exchangeMode);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (msg == "Request Sent") {
        _recipientController.clear();
        _startTimeController.clear();
        _endTimeController.clear();
      }
    }
  }

  void _showExchangeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text("Send Time Access"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _recipientController,
                decoration: const InputDecoration(
                  labelText: "Recipient Username",
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startTimeController,
                      decoration: const InputDecoration(
                        labelText: "Start Time",
                      ),
                      readOnly: true,
                      onTap: () => _selectTime(context, _startTimeController),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _endTimeController,
                      decoration: const InputDecoration(labelText: "End Time"),
                      readOnly: true,
                      onTap: () => _selectTime(context, _endTimeController),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                "Exchange Type:",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              RadioListTile<String>(
                title: const Text('Swap (Trade Slots)'),
                value: 'swap',
                groupValue: _exchangeMode,
                onChanged: (String? value) {
                  setStateDialog(() {
                    _exchangeMode = value!;
                  });
                },
              ),
              RadioListTile<String>(
                title: const Text('Give (Grant Access)'),
                value: 'give',
                groupValue: _exchangeMode,
                onChanged: (String? value) {
                  setStateDialog(() {
                    _exchangeMode = value!;
                  });
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _sendTime();
              },
              child: const Text("Send Request"),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => _buildPendingList(ctx),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              Provider.of<ApiService>(context, listen: false).logout();
              Navigator.pushReplacementNamed(context, '/');
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Current Owner Banner
            Container(
              padding: const EdgeInsets.all(12),
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.blue.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  const Text(
                    "CURRENT OWNER",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Colors.blueAccent,
                    ),
                  ),
                  Text(
                    _currentOwner,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Lock / Unlock Row
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 60),
                      backgroundColor: Colors.green,
                    ),
                    icon: const Icon(Icons.lock_open, color: Colors.white),
                    label: const Text(
                      "UNLOCK",
                      style: TextStyle(fontSize: 18, color: Colors.white),
                    ),
                    onPressed: _unlock,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 60),
                      backgroundColor: Colors.orange,
                    ),
                    icon: const Icon(Icons.lock, color: Colors.white),
                    label: const Text(
                      "LOCK",
                      style: TextStyle(fontSize: 18, color: Colors.white),
                    ),
                    onPressed: _lock,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Exchange Time Button (Full Width)
            SizedBox(
              width: double.infinity,
              height: 60,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.blue, width: 2),
                ),
                icon: const Icon(Icons.swap_horiz, size: 28),
                label: const Text(
                  "EXCHANGE / GIVE TIME",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                onPressed: _showExchangeDialog,
              ),
            ),

            const Spacer(),

            // SOS (Fixed at bottom)
            SizedBox(
              width: double.infinity,
              height: 80,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                icon: const Icon(Icons.warning, color: Colors.white, size: 32),
                label: const Text(
                  "SOS EMERGENCY",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: _sos,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
      // FAB Removed as per request
    );
  }

  Widget _buildPendingList(BuildContext ctx) {
    return AlertDialog(
      title: const Text("Pending Requests"),
      content: SizedBox(
        width: double.maxFinite,
        child: FutureBuilder<List<dynamic>>(
          future: Provider.of<ApiService>(
            context,
            listen: false,
          ).getPendingExchanges(),
          builder: (ctx, snapshot) {
            if (!snapshot.hasData || snapshot.data!.isEmpty) {
              return const Text("No pending requests.");
            }
            return ListView.builder(
              shrinkWrap: true,
              itemCount: snapshot.data!.length,
              itemBuilder: (ctx, i) {
                final req = snapshot.data![i];
                // Try to dynamically show mode? Req doesn't have mode usually unless populated or sent.
                // Assuming backend doesn't populate mode yet or schema was just updated.
                return ListTile(
                  title: Text(
                    "From: ${req['fromUserId']?['username'] ?? 'Unknown'}",
                  ),
                  subtitle: Text("${req['startTime']} - ${req['endTime']}"),
                  trailing: ElevatedButton(
                    child: const Text("Accept"),
                    onPressed: () async {
                      await Provider.of<ApiService>(
                        context,
                        listen: false,
                      ).acceptExchange(req['_id']);
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text("Request Accepted")),
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text("Close"),
        ),
      ],
    );
  }
}
