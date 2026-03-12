import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';

class NfcWriteScreen extends StatefulWidget {
  final String userId;
  const NfcWriteScreen({super.key, required this.userId});

  @override
  State<NfcWriteScreen> createState() => _NfcWriteScreenState();
}

class _NfcWriteScreenState extends State<NfcWriteScreen> {
  ValueNotifier<String> statusMessage = ValueNotifier("Ready to Scan");
  bool _isProcessing = false;

  @override
  void dispose() {
    NfcManager.instance.stopSession();
    super.dispose();
  }

  void _startNfcScan() {
    if (_isProcessing) return;

    statusMessage.value = "Hold phone near tag...";
    NfcManager.instance.startSession(
      pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
      onDiscovered: (NfcTag tag) async {
        if (_isProcessing) return;
        _isProcessing = true;

        try {
          // 1. Extract UID
          String? nfcId;
          final Map<dynamic, dynamic> data = Map<dynamic, dynamic>.from(
            tag.data,
          );
          List<int>? idBytes;

          if (data.containsKey('nfca')) {
            final nfcaData = Map<dynamic, dynamic>.from(data['nfca']);
            idBytes = List<int>.from(nfcaData['identifier']);
          } else if (data.containsKey('nfcb')) {
            final nfcbData = Map<dynamic, dynamic>.from(data['nfcb']);
            idBytes = List<int>.from(nfcbData['identifier']);
          } else if (data.containsKey('nfcf')) {
            final nfcfData = Map<dynamic, dynamic>.from(data['nfcf']);
            idBytes = List<int>.from(nfcfData['identifier']);
          } else if (data.containsKey('nfcv')) {
            final nfcvData = Map<dynamic, dynamic>.from(data['nfcv']);
            idBytes = List<int>.from(nfcvData['identifier']);
          } else if (data.containsKey('isodep')) {
            final isodepData = Map<dynamic, dynamic>.from(data['isodep']);
            idBytes = List<int>.from(isodepData['identifier']);
          } else if (data.containsKey('mifareclassic')) {
            final mifareData = Map<dynamic, dynamic>.from(
              data['mifareclassic'],
            );
            idBytes = List<int>.from(mifareData['identifier']);
          }

          if (idBytes != null) {
            // Convert [0x04, 0xA1] -> "04A1"
            nfcId = idBytes
                .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
                .join();
          }

          if (nfcId == null) {
            statusMessage.value = "Error: Could not read Tag UID";
            NfcManager.instance.stopSession();
            _isProcessing = false;
            return;
          }

          // 2. Link to User via API
          statusMessage.value = "Card UID: $nfcId\nLinking to User...";

          final success = await Provider.of<ApiService>(
            context,
            listen: false,
          ).linkNfcToUser(widget.userId, nfcId);

          if (success) {
            statusMessage.value = "SUCCESS! Card Linked.\nUID: $nfcId";
          } else {
            statusMessage.value =
                "FAILED to Link Card.\nCheck Server Connection.";
          }
        } catch (e) {
          statusMessage.value = "Error: $e";
        } finally {
          _isProcessing = false;
          NfcManager.instance.stopSession();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Link NFC Card')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.nfc, size: 80, color: Colors.blue),
              const SizedBox(height: 20),
              const Text(
                'Link Physical Card',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'User ID: ${widget.userId}',
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 40),
              ValueListenableBuilder<String>(
                valueListenable: statusMessage,
                builder: (context, value, _) => Text(
                  value,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 40),
              ElevatedButton.icon(
                onPressed: _startNfcScan,
                icon: const Icon(Icons.sensors),
                label: const Text('Scan & Key Card'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
