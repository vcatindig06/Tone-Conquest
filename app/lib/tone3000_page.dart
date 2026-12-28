import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'brand.dart';
import 'engine.dart';

const String _tone3000Home = 'https://www.tone3000.com/';

const Color _pageBackground = Color(0xFF0B1320);
const Color _pageBar = Color(0xFF0E1724);
const Color _pageAccent = toneConquestOrange;
const Color _pageText = Color(0xFFE2E8F0);
const Color _pageMuted = Color(0xFFA7B5C7);

/// In-app TONE3000 website browser.
///
/// Users sign in, browse, download NAM captures into the local library, and
/// upload their own captures through the TONE3000 website file picker.
class Tone3000Page extends StatefulWidget {
  const Tone3000Page({super.key, this.onLibraryChanged});

  final Future<void> Function()? onLibraryChanged;

  @override
  State<Tone3000Page> createState() => _Tone3000PageState();
}

class _Tone3000PageState extends State<Tone3000Page> {
  late final WebViewController _controller;
  final Map<String, _PendingDownload> _downloads = {};
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_pageBackground)
      ..addJavaScriptChannel(
        'Tone3000Bridge',
        onMessageReceived: _onBridgeMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _failed = false;
              });
            }
          },
          onPageFinished: (_) async {
            if (mounted) setState(() => _loading = false);
            await _installDownloadHook();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == false || !mounted) return;
            setState(() {
              _loading = false;
              _failed = true;
            });
          },
          onNavigationRequest: (request) {
            final url = request.url;
            if (url.startsWith('blob:')) {
              _runBlobDownload(url);
              return NavigationDecision.prevent;
            }
            final uri = Uri.tryParse(url);
            if (uri != null &&
                (uri.path.toLowerCase().endsWith('.nam') ||
                    uri.path.toLowerCase().endsWith('.aidax'))) {
              _fetchExternalDownload(url, uri.pathSegments.last);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setOnShowFileSelector((params) async {
        try {
          final uri = await EngineChannel.pickUploadFile();
          return uri == null ? <String>[] : <String>[uri];
        } catch (_) {
          return <String>[];
        }
      });
    }
    _controller.loadRequest(Uri.parse(_tone3000Home));
  }

  Future<void> _installDownloadHook() async {
    try {
      await _controller.runJavaScript(_downloadHookScript);
    } catch (_) {
      // The website can still be used if the hook cannot be installed.
    }
  }

  Future<void> _runJavaScript(String script) async {
    try {
      await _controller.runJavaScript(script);
    } catch (_) {
      // Ignore; the page may have already released the blob.
    }
  }

  Future<void> _runBlobDownload(String url) {
    return _runJavaScript('''
      (function() {
        var blob = window.__tcBlobs && window.__tcBlobs.get(${jsonEncode(url)});
        if (blob) window.__tcSendBlob('tone3000-model.nam', blob);
      })();
    ''');
  }

  Future<void> _fetchExternalDownload(String url, String fileName) {
    return _runJavaScript('''
      (async function() {
        try {
          var response = await fetch(${jsonEncode(url)}, { credentials: 'include' });
          if (!response.ok) throw new Error('Download failed');
          window.__tcSendBlob(${jsonEncode(fileName)}, await response.blob());
        } catch (error) {
          window.Tone3000Bridge.postMessage(JSON.stringify({
            type: 'error',
            message: 'Download failed: ' + (error && error.message ? error.message : 'unknown error')
          }));
        }
      })();
    ''');
  }

  Future<void> _onBridgeMessage(JavaScriptMessage message) async {
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) return;
      data = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    final type = data['type'];
    if (type == 'error') {
      _showNotice(
        (data['message'] ?? 'TONE3000 download failed.').toString(),
      );
      return;
    }
    final id = (data['id'] ?? '').toString();
    if (type == 'start') {
      _downloads[id] = _PendingDownload(
        name: (data['name'] ?? 'tone3000-model.nam').toString(),
      );
      return;
    }
    if (type == 'chunk') {
      _downloads[id]?.base64.write((data['data'] ?? '').toString());
      return;
    }
    if (type != 'end') return;
    final pending = _downloads.remove(id);
    if (pending == null) return;
    await _saveDownload(pending);
  }

  Future<void> _saveDownload(_PendingDownload pending) async {
    try {
      final bytes = base64Decode(pending.base64.toString());
      final saved = await EngineChannel.saveNamModel(pending.name, bytes);
      if (!mounted) return;
      await widget.onLibraryChanged?.call();
      if (!mounted) return;
      _showNotice(
        saved == null || saved.isEmpty
            ? 'NAM capture saved to your library.'
            : 'Saved $saved to your NAM library.',
      );
    } catch (error) {
      if (!mounted) return;
      _showNotice('Could not save the download: $error');
    }
  }

  void _showNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _pageBackground,
      appBar: AppBar(
        backgroundColor: _pageBar,
        foregroundColor: _pageText,
        title: const Text(
          'TONE3000',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.6),
        ),
        actions: [
          IconButton(
            key: const ValueKey('tone3000-reload'),
            tooltip: 'Reload TONE3000',
            onPressed: () {
              setState(() {
                _loading = true;
                _failed = false;
              });
              _controller.reload();
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            key: const ValueKey('tone3000-home'),
            tooltip: 'TONE3000 home',
            onPressed: () {
              setState(() {
                _loading = true;
                _failed = false;
              });
              _controller.loadRequest(Uri.parse(_tone3000Home));
            },
            icon: const Icon(Icons.home_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_loading)
            const LinearProgressIndicator(
              minHeight: 2,
              color: _pageAccent,
              backgroundColor: Color(0xFF1A2635),
            ),
          Expanded(
            child: _failed
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          color: _pageMuted,
                          size: 36,
                        ),
                        const SizedBox(height: ToneSpacing.sm),
                        const Text(
                          'Could not reach TONE3000.',
                          style: TextStyle(
                            color: _pageText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.dense),
                        FilledButton.icon(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _failed = false;
                            });
                            _controller.reload();
                          },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : WebViewWidget(controller: _controller),
          ),
        ],
      ),
    );
  }
}

class _PendingDownload {
  _PendingDownload({required this.name});

  final String name;
  final StringBuffer base64 = StringBuffer();
}

const String _downloadHookScript = r'''
(function() {
  if (window.__tcDownloadHook) return;
  window.__tcDownloadHook = true;
  window.__tcBlobs = new Map();

  function post(payload) {
    try {
      window.Tone3000Bridge.postMessage(JSON.stringify(payload));
    } catch (error) {}
  }

  window.__tcSendBlob = function(name, blob) {
    try {
      if (!blob || blob.size === 0) {
        post({ type: 'error', message: 'The download was empty.' });
        return;
      }
      if (blob.size > 512 * 1024 * 1024) {
        post({ type: 'error', message: 'The file is larger than the 512 MB limit.' });
        return;
      }
      var reader = new FileReader();
      reader.onload = function() {
        try {
          var dataUrl = String(reader.result || '');
          var comma = dataUrl.indexOf(',');
          var base64 = comma >= 0 ? dataUrl.slice(comma + 1) : '';
          var id = Date.now() + '-' + Math.random().toString(36).slice(2);
          post({ type: 'start', id: id, name: name || 'tone3000-model.nam' });
          // Keep each bridge message small so large .nam files arrive intact.
          for (var i = 0; i < base64.length; i += 256 * 1024) {
            post({ type: 'chunk', id: id, data: base64.slice(i, i + 256 * 1024) });
          }
          post({ type: 'end', id: id });
        } catch (error) {
          post({ type: 'error', message: 'Could not read the downloaded file.' });
        }
      };
      reader.onerror = function() {
        post({ type: 'error', message: 'Could not read the downloaded file.' });
      };
      reader.readAsDataURL(blob);
    } catch (error) {
      post({ type: 'error', message: 'Could not read the downloaded file.' });
    }
  };

  var originalCreate = URL.createObjectURL.bind(URL);
  URL.createObjectURL = function(object) {
    var url = originalCreate(object);
    try {
      if (object && typeof object.size === 'number') {
        window.__tcBlobs.set(url, object);
      }
    } catch (error) {}
    return url;
  };

  // Anchor.click() also fires a click event, so this catches user taps and
  // programmatic download links.
  document.addEventListener('click', function(event) {
    var anchor = event.target && event.target.closest
      ? event.target.closest('a')
      : null;
    if (!anchor) return;
    var blob = window.__tcBlobs.get(anchor.href || '');
    if (!blob) return;
    event.preventDefault();
    event.stopPropagation();
    window.__tcSendBlob(
      anchor.getAttribute('download') || anchor.download || 'tone3000-model.nam',
      blob
    );
  }, true);
})();
''';
