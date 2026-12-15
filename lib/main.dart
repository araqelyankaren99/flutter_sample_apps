import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter_sample_apps/constants.dart';
import 'package:flutter_tts/flutter_tts.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: const _HomePage());
  }
}

class _HomePage extends StatefulWidget {
  const _HomePage();

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  final _flutterTTS = FlutterTts();
  bool _isLoading = false;
  bool _isProcess = false;
  bool _isPaused = false;
  String? _error;
  List<Map> _voices = [];
  Map? _currentVoice;
  int? _currentWordStart;
  int? _currentWordEnd;

  @override
  void initState() {
    super.initState();
    _initTTS();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _initTTS() async {
    _flutterTTS.setProgressHandler(_onTTSProgressHandler);
    _flutterTTS.setCompletionHandler(_resetPausedState);
    _flutterTTS.setCancelHandler(_resetPausedState);
    try {
      await _flutterTTS.setSharedInstance(true);
      await _flutterTTS.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [IosTextToSpeechAudioCategoryOptions.defaultToSpeaker],
        IosTextToSpeechAudioMode.defaultMode,
      );
      await _flutterTTS.setVolume(1.0);
      if (_isLoading) {
        return;
      }
      _isLoading = true;
      setState(() {});

      final data = await _flutterTTS.getVoices;
      List<Map> voices = List<Map>.from(data);
      _voices = voices;
      log(voices.toString());
      if (voices.isNotEmpty) {
        final firstVoice = _voices.firstWhere(
          (voice) => voice['locale'] == 'en-US' && voice['name'] == 'Samantha',
          orElse:
              () => _voices.firstWhere(
                (voice) => voice['locale'] == 'en-US',
                orElse: () => _voices.first,
              ),
        );
        _currentVoice = firstVoice;
        await _setVoice(firstVoice);
      }
    } on Object catch (error) {
      _error = error.toString();
    } finally {
      _isLoading = false;
      setState(() {});
    }
  }

  Future<void> _setVoice(Map voice) async {
    final previousVoice = _currentVoice;
    try {
      await _flutterTTS.stop();
      _currentWordStart = null;
      _currentWordEnd = null;
      _currentVoice = voice;
      setState(() {});

    await _flutterTTS.setVoice({
      'name': voice['name'].toString(),
      'locale': voice['locale'].toString(),
        if (voice['identifier'] != null)
          'identifier': voice['identifier'].toString(),
      });
    } on Object catch (error) {
      _currentVoice = previousVoice;
      log('setVoice failed: $error');
    setState(() {});
    }
  }
  

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: Column(
        children: [
          FloatingActionButton(
            onPressed: _onStartTTSProcess,
            child: Icon(Icons.speaker_phone),
          ),
          FloatingActionButton(
            onPressed: _onStopTTSProcess,
            child: Icon(Icons.stop_circle_rounded),
          ),
          FloatingActionButton(
            onPressed: _onPauseContinueTTSProcess,
            child: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
          ),
        ],
      ),
      body:
          _isLoading
              ? Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                child: Padding(
                  padding: EdgeInsets.only(left: 16, right: 16),
                  child: Text(
                    _error ?? '',
                    style: TextStyle(color: Colors.red, fontSize: 15),
                  ),
                ),
              )
              : SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(left: 16, right: 16),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.max,
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        DropdownButton(
                          value: _currentVoice,
                          items:
                              _voices.map((element) {
                                return DropdownMenuItem(
                                  value: element,
                                  child: Text('${element['name']} (${element['locale']})'),
                                );
                              }).toList(),
                          onChanged: _onDropDownValueChanged,
                        ),
                        RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: TextStyle(
                              fontWeight: FontWeight.w300,
                              fontSize: 20,
                              color: Colors.black,
                            ),
                            children: [
                              TextSpan(
                                text: ttsInput.substring(0, _currentWordStart),
                              ),
                              if (_currentWordStart != null)
                                TextSpan(
                                  text: ttsInput.substring(
                                    _currentWordStart!,
                                    _currentWordEnd,
                                  ),
                                  style: TextStyle(
                                    color: Colors.white,
                                    backgroundColor: Colors.purpleAccent,
                                  )
                                ),
                              if(_currentWordEnd != null)
                                TextSpan(
                                  text: ttsInput.substring(_currentWordEnd!),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
    );
  }

  Future<void> _onStartTTSProcess() async {
    try {
      if(_isProcess){
        return;
      }
      _isProcess = true;
      setState(() {});
      await _flutterTTS.speak(ttsInput);
    }
    finally {
      _isProcess = false;
      setState(() {});
    }
  }

  void _resetPausedState() {
    if (!mounted) {
      return;
    }
    _isPaused = false;
    setState(() {});
  }

  /// Pauses speech at the current word.
  Future<void> _onPauseTTSProcess() async {
    await _flutterTTS.pause();
    _isPaused = true;
    setState(() {});
  }

  /// Continues paused speech. On iOS, speak() while paused resumes from where
  /// it stopped (flutter_tts has no separate resume call).
  Future<void> _onContinueTTSProcess() async {
    _isPaused = false;
    setState(() {});
    await _flutterTTS.speak(ttsInput);
  }

  Future<void> _onPauseContinueTTSProcess() async {
    if (_isPaused) {
      await _onContinueTTSProcess();
    } else {
      await _onPauseTTSProcess();
    }
  }

  Future<void> _onStopTTSProcess() async {
    try {
      await _flutterTTS.stop();
    } finally {
      _isProcess = false;
      _isPaused = false;
      _currentWordStart = null;
      _currentWordEnd = null;
      setState(() {});
    }
  }

  void _onDropDownValueChanged(Map? voice) {
    if (voice == null) {
      return;
    }
    _setVoice(voice);
  }

  void _onTTSProgressHandler(String text, int start, int end, String word) {
    _currentWordStart = start;
    _currentWordEnd = end;
    setState(() {});
  }
}
