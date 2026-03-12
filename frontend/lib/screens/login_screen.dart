import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Start discovery
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ApiService>(context, listen: false).findServer();
    });
  }

  void _showManualConnectDialog() {
    final ipController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Enter Server IP"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Enter the IP address shown on your laptop (e.g., 192.168.137.1)",
            ),
            TextField(
              controller: ipController,
              decoration: const InputDecoration(hintText: "192.168.x.x"),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              final ip = ipController.text.trim();
              if (ip.isNotEmpty) {
                Provider.of<ApiService>(
                  context,
                  listen: false,
                ).setManualUrl(ip);
                Navigator.pop(context);
              }
            },
            child: const Text("Connect"),
          ),
        ],
      ),
    );
  }

  void _login() async {
    final api = Provider.of<ApiService>(context, listen: false);
    if (api.baseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Server not found. Check connection.")),
      );
      return;
    }

    setState(() => _isLoading = true);
    // login now returns String? (null if success, error message if failed)
    final errorMsg = await api.login(
      _usernameController.text,
      _passwordController.text,
    );
    setState(() => _isLoading = false);

    if (errorMsg == null) {
      // Success
      if (!mounted) return;
      if (api.role == 'admin') {
        Navigator.pushReplacementNamed(context, '/admin');
      } else {
        Navigator.pushReplacementNamed(context, '/user');
      }
    } else {
      // Failure
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("Login Failed"),
          content: Text(errorMsg),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("OK"),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Smart Locker Login')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Consumer<ApiService>(
          builder: (context, api, child) {
            if (api.isSearching) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    const Text("Searching for Locker System..."),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: _showManualConnectDialog,
                      child: const Text("Connect Manually"),
                    ),
                  ],
                ),
              );
            }

            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (api.baseUrl.isEmpty)
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        color: Colors.red.shade100,
                        child: const Row(
                          children: [
                            Icon(Icons.error, color: Colors.red),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                "Server not found. Is the Hotspot on?",
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        onPressed: _showManualConnectDialog,
                        child: const Text("Connect Manually"),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                TextField(
                  controller: _usernameController,
                  decoration: const InputDecoration(labelText: 'Username'),
                ),
                TextField(
                  controller: _passwordController,
                  decoration: const InputDecoration(labelText: 'Password'),
                  obscureText: true,
                ),
                const SizedBox(height: 20),
                _isLoading
                    ? const CircularProgressIndicator()
                    : ElevatedButton(
                        onPressed: _login,
                        child: const Text('Login'),
                      ),
              ],
            );
          },
        ),
      ),
    );
  }
}
