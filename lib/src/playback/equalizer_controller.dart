import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path/path.dart' as p;

import '../library/data/library_repository_paths.dart';
import '../platform/system_log.dart';

final equalizerProvider = ChangeNotifierProvider(
  (ref) => EqualizerController(),
);

const equalizerFrequencies = [
  32,
  64,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];

// First column is preamp gain. Leave headroom in presets that boost bands.
const _tonePresets = <String, List<int>>{
  'flat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'pop': [-3, -1, 1, 2, 1, 0, 2, 3, 2, 1, 0],
  'rock': [-4, 3, 4, 2, 0, -2, -1, 1, 3, 4, 3],
  'vocal': [-3, -5, -3, -2, 0, 1, 2, 3, 2, 0, -1],
  'dance': [-5, 4, 5, 3, 0, -2, -1, 1, 2, 4, 2],
  'electronic': [-4, 4, 3, 0, -2, 0, 1, -1, 2, 3, 4],
  'jazz': [-3, 2, 2, 1, 2, -1, -1, 0, 1, 3, 2],
  'classical': [-3, 2, 1, 0, 0, -1, -1, 0, 2, 3, 3],
  'piano': [-3, -2, -1, 1, 2, 1, 0, 2, 3, 1, 0],
  'acoustic': [-3, 1, 2, 2, 0, -1, 1, 3, 2, 2, 1],
  'hiphop': [-5, 5, 4, 3, 1, -1, -1, 1, 0, 2, 3],
  'bass': [-6, 6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
  'treble': [-5, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5],
  'blues': [-3, 0, 2, 3, 1, 0, 1, 2, 1, 0, -1],
  'country': [-3, -2, 0, 1, 0, -1, 1, 2, 3, 2, 1],
  'ballad': [-3, -2, 0, 2, 2, 1, 2, 2, 0, -1, -2],
  'deepBass': [-8, 8, 6, 3, 0, -2, -1, 0, 0, 1, 0],
  'soft': [-2, -1, 0, 1, 2, 1, 0, -1, -3, -3, -2],
  'smallSpeaker': [-4, -8, -5, 2, 4, 1, 0, 2, 1, -1, -3],
  'spoken': [-4, -7, -5, -3, -1, 1, 3, 4, 2, 0, -3],
};

const reverbIndex = 11;
const decayIndex = 12;
const defaultDecayMs = 1200;

List<int> _withReverb(List<int> gains) => [...gains, 0, defaultDecayMs];

final equalizerPresets = {
  for (final entry in _tonePresets.entries) entry.key: _withReverb(entry.value),
};

// Presets saved before reverb contain just the preamp and ten bands.
List<int> _readCurve(List<dynamic> data) {
  final curve = data.cast<int>();
  return curve.length == reverbIndex ? _withReverb(curve) : curve;
}

class EqualizerController extends ChangeNotifier {
  EqualizerController() {
    ready = _load();
  }

  static const _channel = MethodChannel('smplayer_flutter/equalizer');
  late final Future<void> ready;
  late File _file;
  void Function(String key)? onFailure;
  bool loaded = false;
  bool dialogOpen = false;
  bool enabled = false;
  String preset = 'flat';
  final saved = <String, List<int>>{};
  List<int> _manual = equalizerPresets['flat']!;
  String? _manualSource;
  String? get editTarget => preset == 'manual' ? _manualSource : null;
  List<int> get gains => curveFor(preset);
  List<int> curveFor(String key) =>
      key == 'manual'
          ? _manual
          : key.startsWith('user:')
          ? saved[key.substring(5)]!
          : equalizerPresets[key]!;
  String? get selectedName =>
      preset.startsWith('user:') ? preset.substring(5) : null;
  int? _session;
  bool _disposed = false;
  Timer? _saveTimer;
  Future<void> _saving = Future.value();
  Future<void>? _applying;
  int _revision = 0;
  bool _active = false;
  bool _roomUnavailable = false;

  Future<void> _load() async {
    try {
      _file = File(
        p.join(await defaultSmPlayerUserDataPath(), 'equalizer.json'),
      );
      if (await _file.exists()) {
        final data =
            jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
        for (final entry in (data['saved'] as Map<String, dynamic>).entries) {
          saved[entry.key] = _readCurve(entry.value as List);
        }
        _manualSource = data['manualSource'] as String?;
        _manual = _readCurve(data['manual'] as List);
        preset = data['preset'] as String;
        enabled = data['enabled'] as bool;
      }
      loaded = true;
      if (!_disposed) notifyListeners();
    } catch (error, stack) {
      _failure('eq.storageError', error, stack);
    }
  }

  void _failure(String key, Object error, StackTrace stack) {
    SystemLog.error('Equalizer: $key', error, stack);
    if (!_disposed) onFailure?.call(key);
  }

  void select(String key) {
    preset = key;
    enabled = true;
    _changed();
  }

  void toggle(bool value) {
    enabled = value;
    _changed();
  }

  void adjust(int start, List<int> values) {
    final next = [...gains]..setAll(start, values);
    if (enabled && listEquals(next, gains)) return;
    if (preset != 'manual') _manualSource = selectedName;
    _manual = next;
    preset = 'manual';
    enabled = true;
    _changed(dragging: true);
  }

  void saveAs(String name, String source, List<int> curve) {
    saved[name] = curve;
    if (preset == source) preset = 'user:$name';
    if (source == 'manual') _manualSource = null;
    notifyListeners();
    _save();
  }

  void reorderPresets(int from, int to) {
    if (from == to) return;
    final entries = saved.entries.toList();
    entries.insert(to, entries.removeAt(from));
    saved
      ..clear()
      ..addEntries(entries);
    notifyListeners();
    _save();
  }

  void renamePreset(String old, String name) {
    final entries = [
      for (final entry in saved.entries)
        if (entry.key == old) MapEntry(name, entry.value) else entry,
    ];
    saved
      ..clear()
      ..addEntries(entries);
    if (selectedName == old) preset = 'user:$name';
    if (_manualSource == old) _manualSource = name;
    notifyListeners();
    _save();
  }

  void deletePreset(String name) {
    final curve = saved.remove(name)!;
    if (_manualSource == name || selectedName == name) _manualSource = null;
    if (selectedName == name) {
      _manual = curve;
      preset = 'manual';
    }
    notifyListeners();
    _save();
  }

  void _changed({bool dragging = false}) {
    notifyListeners();
    unawaited(_apply());
    _saveTimer?.cancel();
    if (dragging) {
      _saveTimer = Timer(const Duration(milliseconds: 300), _save);
    } else {
      _save();
    }
  }

  void _save() {
    final json = jsonEncode({
      'enabled': enabled,
      'preset': preset,
      'manual': _manual,
      'manualSource': _manualSource,
      'saved': saved,
    });
    _saving = _saving.then((_) async {
      try {
        await _file.parent.create(recursive: true);
        final temp = File('${_file.path}.tmp');
        await temp.writeAsString(json, flush: true);
        await temp.rename(_file.path);
      } catch (error, stack) {
        _failure('eq.storageError', error, stack);
      }
    });
  }

  Future<void> sessionChanged(int? id) async {
    _session = id;
    await ready;
    if (!_disposed) await _apply();
  }

  Future<void> sourceLoaded() async {
    await ready;
    if (enabled && !_disposed) await _apply();
  }

  Future<void> _apply() {
    _revision++;
    return _applying ??= _drain().whenComplete(() => _applying = null);
  }

  Future<void> _drain() async {
    int sent;
    do {
      sent = _revision;
      if (!enabled && !_active) return;
      final curve = enabled ? gains : null;
      try {
        if (Platform.isWindows) {
          await JustAudioMediaKit.setAudioFilter(_filter(curve));
        } else {
          final applied = await _channel.invokeMethod<bool>('apply', {
            'session': _session,
            'gains': curve,
          });
          if (!_disposed && sent == _revision) {
            if (applied == false && !_roomUnavailable) {
              onFailure?.call('eq.reverbUnavailable');
            }
            _roomUnavailable = applied == false;
          }
        }
        _active = curve != null;
      } catch (error, stack) {
        if (_disposed || sent != _revision) continue;
        enabled = false;
        _active = false;
        _failure('eq.unavailable', error, stack);
        _save();
        notifyListeners();
      }
    } while (sent != _revision && !_disposed);
  }

  String _filter(List<int>? curve) {
    if (curve == null) return '';
    final filters = [
      'volume=${curve.first}dB',
      for (final (i, hz) in equalizerFrequencies.indexed)
        if (curve[i + 1] != 0) 'equalizer=f=$hz:t=q:w=1.414:g=${curve[i + 1]}',
    ];
    final tone = filters.join(',');
    if (curve[reverbIndex] == 0) return 'lavfi=[$tone]';
    final seconds = curve[decayIndex] / 1000;
    final mix = curve[reverbIndex] / 100;
    // Convolve with a repeatable, exponentially decaying room impulse.
    return 'lavfi=[$tone,asplit[dry][send];'
        'anoisesrc=seed=42:d=$seconds,aeval=val(0)*exp(-6.907755*t/$seconds),lowpass=f=6500[ir];'
        '[send][ir]afir=irfmt=mono:irnorm=2:minp=512[room];'
        "[dry][room]amix=inputs=2:weights='${1 - mix * .35} ${mix * .55}':normalize=0]";
  }

  @override
  void dispose() {
    _disposed = true;
    if (_saveTimer?.isActive == true) {
      _saveTimer!.cancel();
      _save();
    }
    super.dispose();
  }
}
