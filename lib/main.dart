import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_sample_apps/constants.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: const _HomePage(),
    );
  }
}

class _HomePage extends StatefulWidget {
  const _HomePage();

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  static const int _sampleRate = 16000;

  final _recorder = AudioRecorder();
  bool _isRecording = false;
  bool _isTranscribing = false;
  String? _error;

  final _textController = TextEditingController(text: initialText);

  @override
  void dispose() {
    _textController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _onTextChanged(String value) async {
    if (_isRecording) {
      await _recorder.stop();
      _isRecording = false;
      setState(() {});
    }
  }

  void _appendRecognizedText(String words) {
    if (words.trim().isEmpty) {
      return;
    }
    final current = _textController.text;
    final needsSpace = current.isNotEmpty && !current.endsWith(' ');
    final updated = current + (needsSpace ? ' ' : '') + words.trim();
    _textController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
  }

  Future<void> _onStartRecording() async {
    _closeKeyboard();
    try {
      _error = null;
      if (!await _recorder.hasPermission()) {
        _error = 'Microphone permission was denied';
        setState(() {});
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/recording_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: _sampleRate,
          numChannels: 1,
        ),
        path: path,
      );
      _isRecording = true;
      setState(() {});
    } on Object catch (error) {
      _error = error.toString();
      setState(() {});
    }
  }

  Future<void> _onStopRecording() async {
    try {
      final path = await _recorder.stop();
      _isRecording = false;
      setState(() {});
      if (path != null) {
        await _transcribe(path);
      }
    } on Object catch (error) {
      _error = error.toString();
      setState(() {});
    }
  }

  Future<void> _transcribe(String path) async {
    _isTranscribing = true;
    setState(() {});
    try {
      final bytes = await File(path).readAsBytes();
      final response = await http.post(
        Uri.parse(
          'https://speech.googleapis.com/v1/speech:recognize'
          '?key=$googleSpeechApiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'config': {
            'encoding': 'LINEAR16',
            'sampleRateHertz': _sampleRate,
            'languageCode': 'hy-AM',
          },
          'audio': {'content': base64Encode(bytes)},
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final results = data['results'] as List<dynamic>? ?? [];
        final transcript = results
            .map((result) {
              final alternatives = result['alternatives'] as List<dynamic>;
              return alternatives.first['transcript'] as String? ?? '';
            })
            .join(' ');
        _appendRecognizedText(transcript);
      } else {
        log('Transcription failed: ${response.statusCode} ${response.body}');
        _error = 'Transcription failed (${response.statusCode})';
      }
    } on Object catch (error) {
      _error = error.toString();
    } finally {
      _isTranscribing = false;
      setState(() {});
    }
  }

  Future<void> _onClearText() async {
    if (_isRecording) {
      await _recorder.stop();
      _isRecording = false;
    }
    _error = null;
    _textController.clear();
    setState(() {});
  }

  void _closeKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _closeKeyboard,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: 16, right: 16),
                  child: Center(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        mainAxisSize: MainAxisSize.max,
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          TextField(
                            controller: _textController,
                            onChanged: _onTextChanged,
                            minLines: 3,
                            maxLines: 6,
                            decoration: InputDecoration(
                              labelText: 'Transcribed text',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          SizedBox(height: 16),
                          if (_isRecording)
                            Text(
                              'Recording…',
                              style: TextStyle(
                                color: Colors.purpleAccent,
                                fontWeight: FontWeight.w500,
                                fontSize: 18,
                              ),
                            ),
                          if (_isTranscribing)
                            Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Text('Transcribing…'),
                                ],
                              ),
                            ),
                          if (_error != null)
                            Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _controlButtons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controlButtons() {
    return Padding(
      padding: EdgeInsets.only(top: 8, bottom: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 12,
        children: [
          FloatingActionButton(
            heroTag: 'start',
            onPressed:
                (_isRecording || _isTranscribing) ? null : _onStartRecording,
            child: Icon(Icons.mic),
          ),
          FloatingActionButton(
            heroTag: 'stop',
            onPressed: _isRecording ? _onStopRecording : null,
            child: Icon(Icons.stop_circle_rounded),
          ),
          FloatingActionButton(
            heroTag: 'clear',
            onPressed: _isTranscribing ? null : _onClearText,
            child: Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}
