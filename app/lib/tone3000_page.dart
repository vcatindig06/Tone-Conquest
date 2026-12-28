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

  Future<void> _runBlobDownload(String url) async {
    try {
      final escaped = jsonEncode(url);
      await _controller.runJavaScript('''
        (function() {
          var url = $escaped;
          var blobs = window.__tcBlobs || new Map();
          var blob = blobs.get(url);
          if (blob) { window.__tcSendBlob(url.split('/').pop() || 'model.nam', blob); }
        })();
      ''');
    } catch (_) {
      // Ignore; the page may have already released the blob.
    }
  }

  Future<void> _fetchExternalDownload(String url, String fileName) async {
    try {
      final escapedUrl = jsonEncode(url);
      final escapedName = jsonEncode(fileName);
      await _controller.runJavaScript('''
        (async function() {
          try {
            var response = await fetch($escapedUrl, { credentials: 'include' });
            if (!response.ok) throw new Error('Download failed');
            var blob = await response.blob();
            window.__tcSendBlob($escapedName, blob);
          } catch (error) {
            Tone3000Bridge.postMessage(JSON.stringify({
              type: 'error',
              message: 'Download failed: ' + (error && error.message ? error.message : 'unknown error')
            }));
          }
        })();
      ''');
    } catch (_) {
      _showNotice('Download failed.');
    }
  }

  String _sanitizeDownloadName(String rawName) {
    var name = rawName.trim();
    if (name.isEmpty) name = 'tone3000-model.nam';
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_');
    final dot = name.lastIndexOf('.');
    final extension = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (extension.isEmpty) {
      name = '$name.nam';
    } else if (extension != 'nam' &&
        extension != 'aidax' &&
        extension != 'json') {
      name = '${name.substring(0, dot)}.nam';
    }
    return name;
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
    if (type == 'start') {
      final id = (data['id'] ?? '').toString();
      final name = _sanitizeDownloadName(
        (data['name'] ?? 'tone3000-model.nam').toString(),
      );
      _downloads[id] = _PendingDownload(name: name);
      return;
    }
    if (type == 'chunk') {
      final id = (data['id'] ?? '').toString();
      final pending = _downloads[id];
      if (pending == null) return;
      pending.base64.write((data['data'] ?? '').toString());
      return;
    }
    if (type == 'end') {
      final id = (data['id'] ?? '').toString();
      final pending = _downloads.remove(id);
      if (pending == null) return;
      await _saveDownload(pending);
    }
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
  window.__tcBlobs = window.__tcBlobs || new Map();

  function post(payload) {
    try {
      if (window.Tone3000Bridge) {
        window.Tone3000Bridge.postMessage(JSON.stringify(payload));
      }
    } catch (error) {}
  }

  window.__tcSendBlob = function(name, blob) {
    try {
      if (!blob) {
        post({ type: 'error', message: 'The download was empty.' });
        return;
      }
      if (blob.size > 256 * 1024 * 1024) {
        post({ type: 'error', message: 'The file is larger than the 256 MB limit.' });
        return;
      }
      var reader = new FileReader();
      reader.onload = function() {
        try {
          var dataUrl = String(reader.result || '');
          var comma = dataUrl.indexOf(',');
          var base64 = comma >= 0 ? dataUrl.slice(comma + 1) : '';
          var id = String(Date.now()) + '-' + Math.random().toString(36).slice(2);
          post({ type: 'start', id: id, name: name || 'tone3000-model.nam' });
          var chunkSize = 256 * 1024;
          for (var i = 0; i < base64.length; i += chunkSize) {
            post({ type: 'chunk', id: id, data: base64.slice(i, i + chunkSize) });
          }
          post({ type: 'end', id: id });
          blobsDelete(name);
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

  function blobsDelete() {}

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

  function handleAnchor(anchor) {
    if (!anchor) return false;
    var href = anchor.href || '';
    if (href.indexOf('blob:') === 0) {
      var blob = window.__tcBlobs.get(href);
      if (blob) {
        var name = anchor.getAttribute('download') || anchor.download || 'tone3000-model.nam';
        window.__tcSendBlob(name, blob);
        return true;
      }
    }
    return false;
  }

  var originalClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function() {
    if (handleAnchor(this)) return;
    return originalClick.apply(this, arguments);
  };

  document.addEventListener('click', function(event) {
    var target = event.target;
    var anchor = target && target.closest ? target.closest('a') : null;
    if (!anchor) return;
    var href = anchor.href || '';
    if (href.indexOf('blob:') === 0 && window.__tcBlobs.get(href)) {
      event.preventDefault();
      event.stopPropagation();
      handleAnchor(anchor);
    }
  }, true);
})();
''';
