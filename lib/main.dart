import 'package:flutter/material.dart';

import 'live_location/live_location_receiver_screen.dart';
import 'live_location/live_location_sender_screen.dart';
import 'socket/socket.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Live Location',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple)),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SocketTransport _transport = SocketService.transport;

  Future<void> _selectTransport(SocketTransport transport) async {
    setState(() => _transport = transport);
    await SocketService.useTransport(transport);
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Live Location')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            SegmentedButton<SocketTransport>(
              segments: [
                for (final transport in SocketTransport.values)
                  ButtonSegment(value: transport, label: Text(transport.label)),
              ],
              selected: {_transport},
              onSelectionChanged: (selection) => _selectTransport(selection.single),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _open(context, const LiveLocationSenderScreen()),
              icon: const Icon(Icons.share_location),
              label: const Text('Share my location'),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(context, const LiveLocationReceiverScreen()),
              icon: const Icon(Icons.location_searching),
              label: const Text('Track a location'),
            ),
          ],
        ),
      ),
    );
  }
}
