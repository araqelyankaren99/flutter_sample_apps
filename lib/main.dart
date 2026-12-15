import 'dart:developer';

import 'package:flutter/foundation.dart';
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
  final _flutterTTS = FlutterTts();
  bool _isLoading = false;
  bool _isProcess = false;
  bool _isPaused = false;
  bool _isSpeaking = false;
  bool _isRestarting = false;
  bool _restartPending = false;
  int _speakOffset = 0;
  String? _error;
  List<Map> _voices = [];
  Map? _currentVoice;
  int? _currentWordStart;
  int? _currentWordEnd;
  static const double _defaultVolume = 1.0;
  static const double _defaultPitch = 1.0;
  static const double _defaultSpeechRate = 0.5;

  final _textController = TextEditingController(text: ttsInput);

  double _volume = _defaultVolume;
  double _pitch = _defaultPitch;
  double _speechRate = _defaultSpeechRate;

  @override
  void initState() {
    super.initState();
    _initTTS();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String get _text => _textController.text;

  int? _clampIndex(int? index) => index?.clamp(0, _text.length).toInt();

  Future<void> _onTextChanged(String value) async {
    _currentWordStart = null;
    _currentWordEnd = null;
    _isPaused = false;
    _isSpeaking = false;
    _restartPending = false;
    _speakOffset = 0;
    setState(() {});
    await _flutterTTS.stop();
  }

  Future<void> _applyConfig() async {
    await _flutterTTS.setVolume(_volume);
    await _applyPitch(_pitch);
    await _flutterTTS.setSpeechRate(_speechRate);
  }

  Future<void> _resetConfig() async {
    _volume = _defaultVolume;
    _pitch = _defaultPitch;
    _speechRate = _defaultSpeechRate;
    setState(() {});
    await _applyConfig();
    await _restartSpeechWithNewConfig();
  }

  Future<void> _applyPitch(double pitch) async {
    final needsWorkaround =
        defaultTargetPlatform == TargetPlatform.iOS && _volume < 0.5;
    if (needsWorkaround) {
      await _flutterTTS.setVolume(1.0);
    }
    await _flutterTTS.setPitch(pitch);
    if (needsWorkaround) {
      await _flutterTTS.setVolume(_volume);
    }
  }

  void _onVolumeChanged(double volume) {
    _volume = volume;
    setState(() {});
  }

  Future<void> _onVolumeChangeEnd(double volume) async {
    await _flutterTTS.setVolume(volume);
    await _restartSpeechWithNewConfig();
  }

  void _onPitchChanged(double pitch) {
    _pitch = pitch;
    setState(() {});
  }

  Future<void> _onPitchChangeEnd(double pitch) async {
    await _applyPitch(pitch);
    await _restartSpeechWithNewConfig();
  }

  void _onSpeechRateChanged(double rate) {
    _speechRate = rate;
    setState(() {});
  }

  Future<void> _onSpeechRateChangeEnd(double rate) async {
    await _flutterTTS.setSpeechRate(rate);
    await _restartSpeechWithNewConfig();
  }

  Widget _settingSlider({
    required String title,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$title: ${value.toStringAsFixed(2)}'),
        Slider(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    );
  }

  Widget _changeVolumeWidget() {
    return _settingSlider(
      title: 'Volume',
      value: _volume,
      min: 0.0,
      max: 1.0,
      onChanged: _onVolumeChanged,
      onChangeEnd: _onVolumeChangeEnd,
    );
  }

  Widget _changePitchWidget() {
    return _settingSlider(
      title: 'Pitch',
      value: _pitch,
      min: 0.5,
      max: 2.0,
      onChanged: _onPitchChanged,
      onChangeEnd: _onPitchChangeEnd,
    );
  }

  Widget _changeSpeechRateWidget() {
    return _settingSlider(
      title: 'Speech rate',
      value: _speechRate,
      min: 0.0,
      max: 1.0,
      onChanged: _onSpeechRateChanged,
      onChangeEnd: _onSpeechRateChangeEnd,
    );
  }

  Widget _configWidget() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _changeVolumeWidget(),
        _changePitchWidget(),
        _changeSpeechRateWidget(),
        TextButton(onPressed: _resetConfig, child: Text('Reset to defaults')),
      ],
    );
  }

  Future<void> _initTTS() async {
    _flutterTTS.setProgressHandler(_onTTSProgressHandler);
    _flutterTTS.setStartHandler(_onTTSStarted);
    _flutterTTS.setCompletionHandler(_resetPausedState);
    _flutterTTS.setCancelHandler(_resetPausedState);
    try {
      await _flutterTTS.setSharedInstance(true);
      await _flutterTTS.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [IosTextToSpeechAudioCategoryOptions.defaultToSpeaker],
        IosTextToSpeechAudioMode.defaultMode,
      );
      await _applyConfig();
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _closeKeyboard,
      child: Scaffold(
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
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  DropdownButton(
                                    value: _currentVoice,
                                    items:
                                        _voices.map((element) {
                                          return DropdownMenuItem(
                                            value: element,
                                            child: Text(
                                              '${element['name']} (${element['locale']})',
                                            ),
                                          );
                                        }).toList(),
                                    onChanged: _onDropDownValueChanged,
                                  ),
                                  _configWidget(),
                                  TextField(
                                    controller: _textController,
                                    onChanged: _onTextChanged,
                                    minLines: 3,
                                    maxLines: 6,
                                    decoration: InputDecoration(
                                      labelText: 'Text to speak',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  SizedBox(height: 16),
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
                                          text: _text.substring(
                                            0,
                                            _clampIndex(_currentWordStart),
                                          ),
                                        ),
                                        if (_currentWordStart != null)
                                          TextSpan(
                                            text: _text.substring(
                                              _clampIndex(_currentWordStart)!,
                                              _clampIndex(_currentWordEnd),
                                            ),
                                            style: TextStyle(
                                              color: Colors.white,
                                              backgroundColor:
                                                  Colors.purpleAccent,
                                            ),
                                          ),
                                        if (_currentWordEnd != null)
                                          TextSpan(
                                            text: _text.substring(
                                              _clampIndex(_currentWordEnd)!,
                                            ),
                                          ),
                                      ],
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
            onPressed: _onStartTTSProcess,
            child: Icon(Icons.speaker_phone),
          ),
          FloatingActionButton(
            heroTag: 'stop',
            onPressed: _onStopTTSProcess,
            child: Icon(Icons.stop_circle_rounded),
          ),
          FloatingActionButton(
            heroTag: 'pause',
            onPressed: _onPauseContinueTTSProcess,
            child: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
          ),
        ],
      ),
    );
  }

  void _closeKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _onStartTTSProcess() async {
    try {
      if (_isProcess) {
        return;
      }
      _isProcess = true;
      _speakOffset = 0;
      _restartPending = false;
      setState(() {});
      await _flutterTTS.speak(_text);
    } finally {
      _isProcess = false;
      setState(() {});
    }
  }

  void _onTTSStarted() {
    _isSpeaking = true;
  }

  void _resetPausedState() {
    if (!mounted || _isRestarting) {
      return;
    }
    _isSpeaking = false;
    _isPaused = false;
    setState(() {});
  }

  Future<void> _restartSpeechWithNewConfig() async {
    final start = _currentWordStart;
    if (start == null || !(_isSpeaking || _isPaused)) {
      return;
    }
    final from = _clampIndex(start)!;
    _isRestarting = true;
    try {
      await _flutterTTS.stop();
      await Future.delayed(const Duration(milliseconds: 100));
    } finally {
      _isRestarting = false;
    }
    _speakOffset = from;
    if (_isPaused) {
      _restartPending = true;
      _isSpeaking = false;
      return;
    }
    await _flutterTTS.speak(_text.substring(from));
  }

  Future<void> _onPauseTTSProcess() async {
    await _flutterTTS.pause();
    _isPaused = true;
    setState(() {});
  }

  Future<void> _onContinueTTSProcess() async {
    _isPaused = false;
    setState(() {});
    if (_restartPending) {
      _restartPending = false;
      await _flutterTTS.speak(_text.substring(_speakOffset));
      return;
    }
    await _flutterTTS.speak(_text);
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
      _isSpeaking = false;
      _restartPending = false;
      _speakOffset = 0;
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
    _currentWordStart = start + _speakOffset;
    _currentWordEnd = end + _speakOffset;
    setState(() {});
  }
}
