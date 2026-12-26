import 'dart:async';

import 'engine.dart';

/// Collects one row of audio metrics per second while the engine is running.
/// The sampler is intended for debug and profile builds only.
class AudioSampler {
  AudioSampler._();

  static final AudioSampler instance = AudioSampler._();

  Timer? _timer;
  final Stopwatch _watch = Stopwatch();
  final List<String> _rows = <String>[];
  int _sampleCount = 0;
  String? lastPath;

  bool get isRunning => _timer != null;

  int get sampleCount => _sampleCount;

  String get csv {
    if (_rows.isEmpty) {
      return 'time_s,cpu_percent,pss_percent,input_peak,output_peak,'
          'input_clips,output_clips,missed_deadlines,avg_block_ms,max_block_ms,'
          'non_finite,session_s\n';
    }
    return _rows.join('\n') + '\n';
  }

  void start() {
    if (_timer != null) return;
    _rows.clear();
    _rows.add(
      'time_s,cpu_percent,pss_percent,input_peak,output_peak,'
      'input_clips,output_clips,missed_deadlines,avg_block_ms,max_block_ms,'
      'non_finite,session_s',
    );
    _sampleCount = 0;
    _watch
      ..reset()
      ..start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _sample());
  }

  Future<void> _sample() async {
    final cpu = await EngineChannel.cpuLoadPercent();
    final pss = await EngineChannel.memoryUsagePercent();
    final inputPeak = await EngineChannel.takeInputPeakLevel();
    final outputPeak = await EngineChannel.takePeakLevel();
    final inputClips = await EngineChannel.takeInputClipCount();
    final outputClips = await EngineChannel.takeOutputClipCount();
    final missed = await EngineChannel.takeMissedBlockDeadlineCount();
    final avgBlock = await EngineChannel.takeAvgBlockTimeMs();
    final maxBlock = await EngineChannel.takeMaxBlockTimeMs();
    final nonFinite = await EngineChannel.takeNonFiniteSampleCount();
    final session = await EngineChannel.sessionSeconds();
    _rows.add(
      '${(_watch.elapsedMilliseconds / 1000).toStringAsFixed(3)},${cpu.toStringAsFixed(2)},'
      '${pss.toStringAsFixed(2)},${inputPeak.toStringAsFixed(6)},'
      '${outputPeak.toStringAsFixed(6)},$inputClips,$outputClips,$missed,'
      '${avgBlock.toStringAsFixed(3)},${maxBlock.toStringAsFixed(3)},'
      '$nonFinite,${session.toStringAsFixed(3)}',
    );
    _sampleCount++;
  }

  Future<String?> stop() async {
    _timer?.cancel();
    _timer = null;
    _watch.stop();
    lastPath = await EngineChannel.writeSamplerCsv(csv);
    return lastPath;
  }
}
