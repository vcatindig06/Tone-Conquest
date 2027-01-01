import 'dart:async';

import 'package:flutter/scheduler.dart';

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
  int _frameCount = 0;
  int _buildTotalUs = 0;
  int _buildMaxUs = 0;
  int _rasterTotalUs = 0;
  int _rasterMaxUs = 0;

  bool get isRunning => _timer != null;

  int get sampleCount => _sampleCount;

  static const String _header =
      'time_s,cpu_percent,pss_percent,input_peak,output_peak,'
      'input_clips,output_clips,missed_deadlines,avg_block_ms,max_block_ms,'
      'non_finite,session_s,frame_count,avg_frame_build_ms,max_frame_build_ms,'
      'avg_frame_raster_ms,max_frame_raster_ms';

  String get csv {
    if (_rows.isEmpty) {
      return '$_header\n';
    }
    return _rows.join('\n') + '\n';
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final buildUs = timing.buildDuration.inMicroseconds;
      final rasterUs = timing.rasterDuration.inMicroseconds;
      _frameCount++;
      _buildTotalUs += buildUs;
      _rasterTotalUs += rasterUs;
      if (buildUs > _buildMaxUs) _buildMaxUs = buildUs;
      if (rasterUs > _rasterMaxUs) _rasterMaxUs = rasterUs;
    }
  }

  void _resetFrameMetrics() {
    _frameCount = 0;
    _buildTotalUs = 0;
    _buildMaxUs = 0;
    _rasterTotalUs = 0;
    _rasterMaxUs = 0;
  }

  void start() {
    if (_timer != null) return;
    _rows.clear();
    _rows.add(_header);
    _sampleCount = 0;
    _resetFrameMetrics();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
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
    final frames = _frameCount;
    final avgBuild = frames == 0 ? 0.0 : _buildTotalUs / frames / 1000;
    final avgRaster = frames == 0 ? 0.0 : _rasterTotalUs / frames / 1000;
    final maxBuild = _buildMaxUs / 1000;
    final maxRaster = _rasterMaxUs / 1000;
    _resetFrameMetrics();
    _rows.add(
      '${(_watch.elapsedMilliseconds / 1000).toStringAsFixed(3)},${cpu.toStringAsFixed(2)},'
      '${pss.toStringAsFixed(2)},${inputPeak.toStringAsFixed(6)},'
      '${outputPeak.toStringAsFixed(6)},$inputClips,$outputClips,$missed,'
      '${avgBlock.toStringAsFixed(3)},${maxBlock.toStringAsFixed(3)},'
      '$nonFinite,${session.toStringAsFixed(3)},$frames,'
      '${avgBuild.toStringAsFixed(3)},${maxBuild.toStringAsFixed(3)},'
      '${avgRaster.toStringAsFixed(3)},${maxRaster.toStringAsFixed(3)}',
    );
    _sampleCount++;
  }

  Future<String?> stop() async {
    _timer?.cancel();
    _timer = null;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _watch.stop();
    lastPath = await EngineChannel.writeSamplerCsv(csv);
    return lastPath;
  }

  Future<bool> shareLast() async {
    final path = lastPath;
    if (path == null) return false;
    return EngineChannel.shareSamplerCsv(path);
  }
}
