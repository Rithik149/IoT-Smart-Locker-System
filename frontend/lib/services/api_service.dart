import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart'; // Contains ChangeNotifier via Foundation
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService with ChangeNotifier {
  // Discovery
  String _baseUrl = ""; // Will be set automatically
  bool _isSearching = true;

  String get baseUrl => _baseUrl;
  bool get isSearching => _isSearching;

  void setManualUrl(String ipInput) {
    // Remove http://, https://, and trailing slashes
    String ip = ipInput
        .replaceAll(RegExp(r'https?://'), '')
        .replaceAll('/', '')
        .trim();
    _baseUrl = "http://$ip:3000/api";
    _isSearching = false;
    notifyListeners();
  }

  String? _token;
  String? _userId;
  String? _role;

  String? get token => _token;
  String? get role => _role;

  bool get isAuthenticated => _token != null;

  // --- UDP Discovery ---
  Future<bool> findServer() async {
    _isSearching = true;
    notifyListeners();
    print("Searching for server...");

    try {
      RawDatagramSocket.bind(InternetAddress.anyIPv4, 0).then((socket) {
        socket.broadcastEnabled = true;
        // Send Broadcast
        final data = "DISCOVER_SMART_LOCKER".codeUnits;
        socket.send(data, InternetAddress("255.255.255.255"), 3001);

        socket.listen((RawSocketEvent e) {
          final datagram = socket.receive();
          if (datagram == null) return;

          String message = String.fromCharCodes(datagram.data);
          if (message == "SMART_LOCKER_HERE") {
            String serverIp = datagram.address.address;
            _baseUrl = "http://$serverIp:3000/api";
            _isSearching = false;
            print("Server found at: $_baseUrl");
            notifyListeners();
            socket.close();
          }
        });
      });

      // Timeout just in case
      await Future.delayed(const Duration(seconds: 5));
      if (_isSearching) {
        print("Server discovery timed out.");
        _isSearching = false;
        notifyListeners();
        return false;
      }
      return true;
    } catch (e) {
      print("Discovery Error: $e");
      _isSearching = false;
      notifyListeners();
      return false;
    }
  }

  // Returns null on success, error message on failure
  Future<String?> login(String username, String password) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'username': username, 'password': password}),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _token = data['token'];
        _userId = data['userId'];
        _role = data['role'];
        notifyListeners();

        // Save to Shared Prefs
        final prefs = await SharedPreferences.getInstance();
        prefs.setString('token', _token!);
        prefs.setString('userId', _userId!);
        prefs.setString('role', _role!);

        return null; // Success
      } else if (response.statusCode == 401) {
        return "Incorrect Username or Password";
      }
      return "Server Error: ${response.statusCode}";
    } catch (e) {
      print("Login Error: $e");
      return "Connection Failed: $e";
    }
  }

  Future<void> logout() async {
    _token = null;
    _userId = null;
    _role = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    prefs.clear();
  }

  // --- Admin Methods ---

  Future<List<dynamic>> getUsers() async {
    if (_token == null) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/admin/users'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
    } catch (e) {
      print(e);
    }
    return [];
  }

  Future<bool> createUser(Map<String, dynamic> userData) async {
    if (_token == null) return false;
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/admin/users'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: json.encode(userData),
      );
      return response.statusCode == 201;
    } catch (e) {
      print(e);
      return false;
    }
  }

  Future<bool> updateUser(String id, Map<String, dynamic> data) async {
    if (_token == null) return false;
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/admin/users/$id'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: json.encode(data),
      );
      return response.statusCode == 200;
    } catch (e) {
      print(e);
      return false;
    }
  }

  // New method specifically for linking NFC
  Future<bool> linkNfcToUser(String userId, String nfcId) async {
    return updateUser(userId, {'nfcId': nfcId});
  }

  Future<bool> deleteUser(String id) async {
    if (_token == null) return false;
    try {
      print("Attempting to delete user: $id");
      final response = await http.delete(
        Uri.parse('$baseUrl/admin/users/$id'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      print("Delete response: ${response.statusCode} - ${response.body}");
      return response.statusCode == 200;
    } catch (e) {
      print("Delete Error: $e");
      return false;
    }
  }

  Future<List<dynamic>> getLogs() async {
    if (_token == null) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/admin/logs'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
    } catch (e) {
      print(e);
    }
    return [];
  }

  // --- Locker Methods ---

  Future<String> unlockLocker() async {
    if (_token == null) return "Auth Error";
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/locker/unlock'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        return "Unlock Command Sent";
      } else {
        final data = json.decode(response.body);
        return data['message'] ?? "Failed";
      }
    } catch (e) {
      return "Error: $e";
    }
  }

  Future<String> lockLocker() async {
    if (_token == null) return "Auth Error";
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/locker/lock'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        return "Lock Command Sent";
      } else {
        final data = json.decode(response.body);
        return data['message'] ?? "Failed";
      }
    } catch (e) {
      return "Error: $e";
    }
  }

  Future<String> getLockerStatus() async {
    if (_token == null) return "Unknown";
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/locker/status'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['currentOwner'] ?? "None";
      }
    } catch (e) {
      print(e);
    }
    return "Error";
  }

  Future<bool> sendSOS(String details) async {
    if (_token == null) return false;
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/locker/sos'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: json.encode({'details': details}),
      );
      return response.statusCode == 200;
    } catch (e) {
      print(e);
      return false;
    }
  }

  // --- Time Exchange Methods ---

  Future<String> requestExchange(
    String toUsername,
    String startTime,
    String endTime,
    String mode, // 'swap' or 'give'
  ) async {
    if (_token == null) return "Auth Error";
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/locker/exchange/send'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_token',
        },
        body: json.encode({
          'toUsername': toUsername,
          'startTime': startTime,
          'endTime': endTime,
          'mode': mode,
        }),
      );
      if (response.statusCode == 201) return "Request Sent";
      final data = json.decode(response.body);
      return data['message'] ?? "Failed";
    } catch (e) {
      return "Error: $e";
    }
  }

  Future<List<dynamic>> getPendingExchanges() async {
    if (_token == null) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/locker/exchange/pending'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
    } catch (e) {
      print(e);
    }
    return [];
  }

  Future<bool> acceptExchange(String exchangeId) async {
    if (_token == null) return false;
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/locker/exchange/accept/$exchangeId'),
        headers: {'Authorization': 'Bearer $_token'},
      );
      return response.statusCode == 200;
    } catch (e) {
      print(e);
      return false;
    }
  }
}
