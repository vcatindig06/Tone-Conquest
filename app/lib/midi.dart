import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One MIDI device found on the Android USB host bus.
class MidiEndpointDevice {
  const MidiEndpointDevice({
    required this.id,
    required this.name,
    required this.inputPorts,
    required this.outputPorts,
    required this.connected,
  });

  final int id;
  final String name;
  final int inputPorts;
  final int outputPorts;
  final bool connected;

  factory MidiEndpointDevice.fromMap(Map<Object?, Object?> map) {
    return MidiEndpointDevice(
      id: (map['id'] as num?)?.toInt() ?? -1,
      name: map['name'] as String? ?? 'MIDI device',
      inputPorts: (map['inputPorts'] as num?)?.toInt() ?? 0,
      outputPorts: (map['outputPorts'] as num?)?.toInt() ?? 0,
      connected: map['connected'] == true,
    );
  }
}

enum MidiCommandType { programChange, controlChange, nrpn }

/// A decoded MIDI command that the app can act on.
class MidiCommand {
  const MidiCommand({
    required this.type,
    this.channel = 0,
    this.program,
    this.controller,
    this.value = 0,
    this.paramId,
    this.normalized = 0,
  });

  final MidiCommandType type;
  final int channel;
  final int? program;
  final int? controller;
  final int value;
  final int? paramId;
  final double normalized;
}

/// Connection and message bridge to the Android MIDI service.
///
/// The service listens to USB MIDI input ports. Incoming messages are decoded
/// to Program Change, Control Change and NRPN parameter changes.
class MidiService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('app.toneconquest/midi');
  static bool _handlerInstalled = false;
  static MidiService? _activeService;

  List<MidiEndpointDevice> _devices = const [];
  int? _connectedDeviceId;
  String? _connectedName;
  String? _error;
  bool _available = true;
  bool _busy = false;
  MidiCommand? _lastCommand;

  void Function(MidiCommand command)? onCommand;
  final List<void Function(MidiCommand)> _messageListeners = [];

  void addMessageListener(void Function(MidiCommand) listener) {
    if (!_messageListeners.contains(listener)) _messageListeners.add(listener);
  }

  void removeMessageListener(void Function(MidiCommand) listener) {
    _messageListeners.remove(listener);
  }

  List<MidiEndpointDevice> get devices => List.unmodifiable(_devices);
  int? get connectedDeviceId => _connectedDeviceId;
  String? get connectedName => _connectedName;
  bool get connected => _connectedDeviceId != null;
  String? get error => _error;
  bool get available => _available;
  bool get busy => _busy;
  MidiCommand? get lastCommand => _lastCommand;

  MidiService() {
    _activeService = this;
    _installHandler();
  }

  void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      final service = _activeService;
      if (service == null) return null;
      switch (call.method) {
        case 'midiMessage':
          final raw = call.arguments;
          if (raw is List) {
            service._consumeBytes(raw.whereType<num>().map((n) => n.toInt() & 0xFF).toList());
          }
        case 'midiDevicesChanged':
          final raw = call.arguments;
          if (raw is List) {
            service._parseDevices(raw);
            service.notifyListeners();
          } else {
            await service.refreshDevices(silent: true);
          }
        case 'midiConnectionChanged':
          final args = call.arguments;
          if (args is Map) {
            service._setConnection(
              (args['connected'] == true) ? (args['id'] as num?)?.toInt() : null,
              args['name'] as String?,
            );
            service.notifyListeners();
          }
      }
      return null;
    });
  }

  void _parseDevices(Object? raw) {
    if (raw is! List) return;
    _devices = raw
        .whereType<Map>()
        .map((item) => MidiEndpointDevice.fromMap(Map<Object?, Object?>.from(item)))
        .toList(growable: false);
  }

  void _setConnection(int? id, String? name) {
    _connectedDeviceId = id;
    _connectedName = name;
  }

  Future<void> refreshDevices({bool silent = false}) async {
    if (!silent) {
      _busy = true;
      _error = null;
      notifyListeners();
    }
    try {
      await _channel.invokeMethod<void>('refresh');
      final raw = await _channel.invokeMethod<Object?>('listDevices');
      if (raw is List) _parseDevices(raw);
      _available = true;
    } on MissingPluginException {
      _available = false;
      _error = 'MIDI is not available on this device.';
    } on PlatformException catch (error) {
      _available = false;
      _error = error.message ?? 'Could not read MIDI devices.';
    } catch (_) {
      _available = false;
      _error = 'MIDI is not available on this device.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> connect(MidiEndpointDevice device) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final connected = await _channel.invokeMethod<bool>('connect', {'id': device.id}) ?? false;
      if (connected) {
        _setConnection(device.id, device.name);
      } else {
        _error = 'Could not open ${device.name}.';
      }
      await refreshDevices(silent: true);
      return connected;
    } on MissingPluginException {
      _available = false;
      _error = 'MIDI is not available on this device.';
      return false;
    } on PlatformException catch (error) {
      _error = error.message ?? 'Could not connect to ${device.name}.';
      return false;
    } catch (_) {
      _error = 'Could not connect to ${device.name}.';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<void>('disconnect');
    } catch (_) {
      // Ignore when the native MIDI side is unavailable.
    }
    _setConnection(null, null);
    notifyListeners();
  }

  Future<void> send(List<int> bytes) async {
    try {
      await _channel.invokeMethod<void>('send', {'bytes': bytes});
    } catch (_) {
      _error = 'MIDI message could not be sent.';
      notifyListeners();
    }
  }

  // Running-status parser for streamed MIDI bytes.
  int? _status;
  final List<int> _data = [];
  int _nrpnMsb = 0;
  int _nrpnLsb = 0;
  int _nrpnDataMsb = 0;
  int _nrpnDataLsb = 0;
  bool _sysex = false;

  void _consumeBytes(List<int> bytes) {
    for (final byte in bytes) {
      if (byte >= 0xF8) continue; // System real-time messages.
      if (byte == 0xF0) {
        _sysex = true;
        continue;
      }
      if (_sysex) {
        if (byte == 0xF7) _sysex = false;
        continue;
      }
      if (byte >= 0x80) {
        _status = byte;
        _data.clear();
        continue;
      }
      final status = _status;
      if (status == null) continue;
      _data.add(byte);
      final high = status & 0xF0;
      final expected = (high == 0xC0 || high == 0xD0) ? 1 : 2;
      if (_data.length < expected) continue;
      _dispatchMessage(status, List<int>.from(_data));
      _data.clear();
    }
  }

  void _dispatchMessage(int status, List<int> data) {
    final high = status & 0xF0;
    final channel = status & 0x0F;
    if (high == 0xC0 && data.isNotEmpty) {
      final command = MidiCommand(
        type: MidiCommandType.programChange,
        channel: channel,
        program: data[0],
        value: data[0],
      );
      _emit(command);
      return;
    }
    if (high != 0xB0 || data.length < 2) return;
    final cc = data[0];
    final value = data[1];
    final ccCommand = MidiCommand(
      type: MidiCommandType.controlChange,
      channel: channel,
      controller: cc,
      value: value,
    );
    _emit(ccCommand);
    switch (cc) {
      case 99:
        _nrpnMsb = value;
      case 98:
        _nrpnLsb = value;
      case 6:
        _nrpnDataMsb = value;
        _emitNrpn(channel);
      case 38:
        _nrpnDataLsb = value;
        _emitNrpn(channel);
      case 100:
      case 101:
        _nrpnMsb = 0;
        _nrpnLsb = 0;
        _nrpnDataMsb = 0;
        _nrpnDataLsb = 0;
    }
  }

  void _emitNrpn(int channel) {
    final paramId = (_nrpnMsb << 7) | _nrpnLsb;
    final raw = (_nrpnDataMsb << 7) | _nrpnDataLsb;
    _emit(
      MidiCommand(
        type: MidiCommandType.nrpn,
        channel: channel,
        controller: paramId,
        value: raw,
        paramId: paramId,
        normalized: (raw / 16383.0) * 100.0,
      ),
    );
  }

  void _emit(MidiCommand command) {
    _lastCommand = command;
    onCommand?.call(command);
    for (final listener in List.of(_messageListeners)) {
      listener(command);
    }
  }

  @override
  void dispose() {
    onCommand = null;
    _messageListeners.clear();
    if (_activeService == this) _activeService = null;
    super.dispose();
  }
}

/// Visible mapping shown in Settings and used by the MIDI handler.
const List<String> midiMappingHelp = [
  'Program Change 0–9: load preset slot 1–10.',
  'CC 0: mode. Value 0 = Preset, 1 = Scene, 2 = Stomp.',
  'CC 1: select scene A–H with value 0–7.',
  'CC 2 / CC 3: previous / next preset.',
  'CC 5: tap tempo when value is 64 or more.',
  'CC 20–27: toggle stomp switches A–H when value is 64 or more.',
  'NRPN (CC 99/98, then CC 6/38): set any parameter by its parameter id.',
  'MIDI Learn in Settings maps any other CC to a rig parameter.',
];
