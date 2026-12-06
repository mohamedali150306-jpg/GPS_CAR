import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_theme.dart';
import 'car_link.dart';

/// Asks for the car's address (IP printed on the car's Serial monitor, or
/// robotcar.local) and returns it. The last address is remembered.
class ConnectDialog extends StatefulWidget {
  final CarLink link;
  const ConnectDialog({super.key, required this.link});

  @override
  State<ConnectDialog> createState() => _ConnectDialogState();
}

class _ConnectDialogState extends State<ConnectDialog> {
  final _ctrl = TextEditingController(text: '192.168.4.1');

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final h = p.getString('car_host');
      if (h != null && h.isNotEmpty && mounted) setState(() => _ctrl.text = h);
    });
  }

  Future<void> _go() async {
    final host = _ctrl.text.trim();
    if (host.isEmpty) return;
    (await SharedPreferences.getInstance()).setString('car_host', host);
    if (mounted) Navigator.of(context).pop(host);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.bgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(children: [
              Icon(Icons.wifi_rounded, color: AppTheme.blueLight, size: 20),
              SizedBox(width: 8),
              Text('Connect to the car', style: TextStyle(color: AppTheme.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 10),
            const Text(
              '1. Join the car Wi-Fi network GPSCar (password: 12345678) if it is in access-point mode.\n'
              '2. Otherwise connect your phone to the same 2.4 GHz hotspot configured in the ESP32 firmware.\n'
              '3. Enter the car IP. The fallback access-point address is 192.168.4.1.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              autocorrect: false,
              keyboardType: TextInputType.url,
              style: const TextStyle(color: AppTheme.textPrimary, fontFamily: 'monospace'),
              decoration: InputDecoration(
                labelText: 'Car IP address (HTTP port ${CarLink.port})',
                filled: true,
                fillColor: AppTheme.bgDeep,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onSubmitted: (_) => _go(),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _go,
                icon: const Icon(Icons.link_rounded),
                label: const Text('CONNECT'),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.blue, foregroundColor: AppTheme.textPrimary),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
