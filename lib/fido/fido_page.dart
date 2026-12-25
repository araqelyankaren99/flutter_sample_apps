import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fido_service.dart';

class FidoPage extends StatefulWidget {
  const FidoPage({super.key});

  @override
  State<FidoPage> createState() => _FidoPageState();
}

class _FidoPageState extends State<FidoPage> {
  // Optional default: flutter run --dart-define=FIDO_SERVER_URL=https://...
  final _serverUrl = TextEditingController(
    text: const String.fromEnvironment('FIDO_SERVER_URL'),
  );
  final _username = TextEditingController();
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    _serverUrl.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<String> Function(FidoService service, String username) action,
  ) async {
    final serverUrl = _serverUrl.text.trim();
    final username = _username.text.trim();
    if (serverUrl.isEmpty || username.isEmpty) {
      setState(() => _status = 'Enter a server URL and a username.');
      return;
    }
    setState(() {
      _busy = true;
      _status = '';
    });
    String status;
    try {
      status = await action(FidoService(serverUrl: serverUrl), username);
    } on PlatformException catch (e) {
      status = switch (e.code) {
        '11' =>
          'Set up a screen lock, Face ID or fingerprint in the device '
              'settings, then try again.',
        '10' || '13' => 'Cancelled.',
        _ => 'Failed (${e.code}): ${e.message}',
      };
    } on MissingPluginException {
      status = 'FIDO is only available on Android and iOS.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = status;
    });
  }

  void _register() => _run((service, username) async {
    final result = await service.register(username);
    return result.alreadyRegistered
        ? 'Already registered; signed in as $username.'
        : 'Registered $username.';
  });

  void _authenticate() => _run((service, username) async {
    await service.authenticate(username);
    return 'Signed in as $username.';
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('FIDO')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _serverUrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Server URL'),
          ),
          TextField(
            controller: _username,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _register,
            child: const Text('Register'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _authenticate,
            child: const Text('Authenticate'),
          ),
          const SizedBox(height: 24),
          if (_busy) const Center(child: CircularProgressIndicator()),
          Text(_status),
        ],
      ),
    );
  }
}
