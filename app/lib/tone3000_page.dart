import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'brand.dart';
import 'engine.dart';

const String _tone3000Home = 'https://www.tone3000.com/';
const String _tone3000Browse = 'https://www.tone3000.com/models';

const Color _pageBackground = Color(0xFF0B0B0D);
const Color _pageBar = Color(0xFF111114);
const Color _pageBar2 = Color(0xFF1B1B20);
const Color _pageAccent = Color(0xFFFF8A2B);
const Color _pageText = Color(0xFFF2F2F2);
const Color _pageMuted = Color(0xFFA7A7B0);
const Color _logoYellow = Color(0xFFFFE81A);
const Color _logoRed = Color(0xFFE5232A);
const Color _logoBlue = Color(0xFF1A46E8);

/// TONE3000 logo: yellow wordmark with offset red and blue layers.
class Tone3000Logo extends StatelessWidget {
  const Tone3000Logo({super.key, this.height = 20});

  final double height;

  @override
  Widget build(BuildContext context) {
    final fontSize = height * 0.9;
    return Semantics(
      image: true,
      label: 'TONE3000',
      child: Padding(
        padding: EdgeInsets.only(
          left: height * 0.12,
          right: height * 0.12,
          top: height * 0.08,
          bottom: height * 0.14,
        ),
        child: _LogoText(
          text: 'TONE3000',
          fontSize: fontSize,
          lean: true,
        ),
      ),
    );
  }
}

/// Compact T3K mark used on narrow sidebars.
class Tone3000Mark extends StatelessWidget {
  const Tone3000Mark({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    final fontSize = size * 0.5;
    return Semantics(
      image: true,
      label: 'TONE3000',
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _LogoText(text: 'T', fontSize: fontSize, lean: true),
                _LogoText(text: '3K', fontSize: fontSize, lean: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoText extends StatelessWidget {
  const _LogoText({
    required this.text,
    required this.fontSize,
    this.lean = false,
  });

  final String text;
  final double fontSize;
  final bool lean;

  @override
  Widget build(BuildContext context) {
    TextStyle style(Color color) => TextStyle(
          color: color,
          fontFamily: toneBrandFontFamily,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          fontStyle: lean ? FontStyle.italic : FontStyle.normal,
          height: 1.0,
          letterSpacing: -0.4,
        );
    final dx = fontSize * 0.06;
    final dy = fontSize * 0.09;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: Offset(dx, dy),
          child: Text(text, style: style(_logoBlue)),
        ),
        Transform.translate(
          offset: Offset(-dx, 0),
          child: Text(text, style: style(_logoRed)),
        ),
        Text(text, style: style(_logoYellow)),
      ],
    );
  }
}

/// In-app TONE3000 page.
///
/// Users sign in, browse, download NAM captures into the local library, and
/// upload their own captures through the TONE3000 website file picker.
class Tone3000Page extends StatefulWidget {
  const Tone3000Page({
    super.key,
    this.onLibraryChanged,
    this.onOpenLibrary,
  });

  final Future<void> Function()? onLibraryChanged;
  final VoidCallback? onOpenLibrary;

  @override
  State<Tone3000Page> createState() => _Tone3000PageState();
}

enum _DownloadState { downloading, saved, failed }

class _DownloadCardData {
  const _DownloadCardData({
    required this.name,
    required this.state,
    this.savedName,
    this.message,
  });

  final String name;
  final _DownloadState state;
  final String? savedName;
  final String? message;
}

class _Tone3000PageState extends State<Tone3000Page> {
  late final WebViewController _controller;
  final Map<String, _PendingDownload> _downloads = {};
  bool _loading = true;
  bool _failed = false;
  _DownloadCardData? _downloadCard;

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
    _controller.loadRequest(Uri.parse(_tone3000Browse));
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
      final text = (data['message'] ?? 'TONE3000 download failed.').toString();
      if (mounted) {
        setState(() {
          _downloadCard = _DownloadCardData(
            name: _downloadCard?.name ?? 'NAM capture',
            state: _DownloadState.failed,
            message: text,
          );
        });
      }
      _showNotice(text);
      return;
    }
    if (type == 'url') {
      final url = (data['url'] ?? '').toString();
      final name = (data['name'] ?? 'tone3000-model.nam').toString();
      if (url.isNotEmpty) await _fetchExternalDownload(url, name);
      return;
    }
    final id = (data['id'] ?? '').toString();
    if (type == 'start') {
      final name = (data['name'] ?? 'tone3000-model.nam').toString();
      _downloads[id] = _PendingDownload(name: name);
      if (mounted) {
        setState(() {
          _downloadCard = _DownloadCardData(
            name: name,
            state: _DownloadState.downloading,
          );
        });
      }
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
      setState(() {
        _downloadCard = _DownloadCardData(
          name: pending.name,
          state: _DownloadState.saved,
          savedName: saved,
        );
      });
      _showNotice(
        saved == null || saved.isEmpty
            ? 'NAM capture saved to your library.'
            : 'Saved $saved to your NAM library.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloadCard = _DownloadCardData(
          name: pending.name,
          state: _DownloadState.failed,
          message: 'Could not save the download: $error',
        );
      });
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

  String _cleanTitle(String name) {
    var value = name.trim();
    value = value.replaceFirst(
      RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}-'),
      '',
    );
    final dot = value.lastIndexOf('.');
    if (dot > 0) value = value.substring(0, dot);
    return value.isEmpty ? 'NAM capture' : value;
  }

  Widget _browserHeader() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          color: _pageBar,
          padding: const EdgeInsets.symmetric(
            horizontal: ToneSpacing.sm,
            vertical: ToneSpacing.xxs,
          ),
          child: Row(
            children: [
              const Tone3000Logo(height: 22),
              const Spacer(),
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
                icon: const Icon(
                  Icons.home_rounded,
                  color: _pageText,
                  size: 22,
                ),
              ),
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
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: _pageText,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
        Container(
          color: _pageBar2,
          padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xs),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('tone3000-back'),
                tooltip: 'Back',
                onPressed: () => _controller.goBack(),
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _pageMuted,
                  size: 20,
                ),
              ),
              IconButton(
                key: const ValueKey('tone3000-forward'),
                tooltip: 'Forward',
                onPressed: () => _controller.goForward(),
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  color: _pageMuted,
                  size: 20,
                ),
              ),
              IconButton(
                key: const ValueKey('tone3000-refresh'),
                tooltip: 'Refresh page',
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _failed = false;
                  });
                  _controller.reload();
                },
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: _pageText,
                  size: 20,
                ),
              ),
              const Spacer(),
              Tooltip(
                message: widget.onOpenLibrary == null
                    ? 'NAM library'
                    : 'Open NAM library',
                child: InkWell(
                  key: const ValueKey('tone3000-nam-target'),
                  borderRadius: BorderRadius.circular(ToneRadii.control),
                  onTap: widget.onOpenLibrary,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: ToneSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A1B10),
                      borderRadius: BorderRadius.circular(ToneRadii.control),
                      border: Border.all(color: _pageAccent, width: 1.2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'NAM · A2',
                          style: TextStyle(
                            color: _pageAccent,
                            fontFamily: toneUiFontFamily,
                            fontSize: ToneTypeScale.bodySmall,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: ToneSpacing.nano),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: _pageAccent.withValues(alpha: 0.9),
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadCard() {
    final card = _downloadCard;
    if (card == null) return const SizedBox.shrink();
    final title = _cleanTitle(card.savedName ?? card.name);
    return Positioned(
      left: ToneSpacing.sm,
      right: ToneSpacing.sm,
      bottom: ToneSpacing.sm,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Material(
            color: const Color(0xFF17171B),
            elevation: 12,
            borderRadius: BorderRadius.circular(ToneRadii.pill),
            child: Container(
              key: const ValueKey('tone3000-download-card'),
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(ToneRadii.pill),
                border: Border.all(color: const Color(0x22FFFFFF)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Tone3000Logo(height: 16),
                      const Spacer(),
                      IconButton(
                        key: const ValueKey('tone3000-download-close'),
                        tooltip: 'Close',
                        onPressed: () => setState(() => _downloadCard = null),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: _pageText,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(
                      right: ToneSpacing.xs,
                      bottom: ToneSpacing.xs,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ToneTypography.screenTitle.copyWith(
                            color: _pageText,
                            fontSize: ToneTypeScale.titleEmphasis,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.nano),
                        const Text(
                          '@tone3000 · NAM capture',
                          style: TextStyle(
                            color: _pageMuted,
                            fontSize: ToneTypeScale.caption,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.dense),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(ToneSpacing.sm),
                          decoration: BoxDecoration(
                            color: const Color(0xFF232329),
                            borderRadius: BorderRadius.circular(ToneRadii.panel),
                          ),
                          child: switch (card.state) {
                            _DownloadState.downloading => const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _pageAccent,
                                    ),
                                  ),
                                  SizedBox(width: ToneSpacing.sm),
                                  Text(
                                    'Download file…',
                                    style: TextStyle(
                                      color: _pageAccent,
                                      fontFamily: toneUiFontFamily,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            _DownloadState.saved => Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.download_done_rounded,
                                        color: _pageAccent,
                                        size: 18,
                                      ),
                                      SizedBox(width: ToneSpacing.xs),
                                      Flexible(
                                        child: Text(
                                          'Added to your NAM library',
                                          key: ValueKey(
                                            'tone3000-download-saved',
                                          ),
                                          style: TextStyle(
                                            color: _pageAccent,
                                            fontFamily: toneUiFontFamily,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (widget.onOpenLibrary != null) ...[
                                    const SizedBox(height: ToneSpacing.xxs),
                                    TextButton(
                                      key: const ValueKey(
                                        'tone3000-open-library',
                                      ),
                                      onPressed: () {
                                        setState(() => _downloadCard = null);
                                        widget.onOpenLibrary?.call();
                                      },
                                      child: const Text('Open NAM library'),
                                    ),
                                  ],
                                ],
                              ),
                            _DownloadState.failed => Text(
                                card.message ?? 'Download failed.',
                                textAlign: TextAlign.center,
                                style: ToneTypography.description.copyWith(
                                  color: Color(0xFFFF8B80),
                                ),
                              ),
                          },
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
    );
  }

  Widget _body() {
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, color: _pageMuted, size: 36),
            const SizedBox(height: ToneSpacing.sm),
            Text(
              'Could not reach TONE3000.',
              style: ToneTypography.screenTitle.copyWith(color: _pageText),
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
      );
    }
    return Stack(
      children: [
        Positioned.fill(child: WebViewWidget(controller: _controller)),
        if (_downloadCard != null) _buildDownloadCard(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _pageBackground,
      child: Column(
        children: [
          _browserHeader(),
          if (_loading)
            const LinearProgressIndicator(
              minHeight: 2,
              color: _pageAccent,
              backgroundColor: Color(0xFF1A2635),
            ),
          Expanded(child: _body()),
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
    var href = anchor.href || '';
    var blob = window.__tcBlobs.get(href);
    if (blob) {
      event.preventDefault();
      event.stopPropagation();
      window.__tcSendBlob(
        anchor.getAttribute('download') || anchor.download || 'tone3000-model.nam',
        blob
      );
      return;
    }
    // Direct model links (for example a server-hosted .nam file).
    var downloadName = anchor.getAttribute('download') || anchor.download || '';
    var isModelLink = /\.(nam|aidax)(\?|$)/i.test(href) || downloadName.length > 0;
    if (href && href.indexOf('blob:') !== 0 && isModelLink &&
        href.indexOf('http') === 0) {
      event.preventDefault();
      event.stopPropagation();
      var name = downloadName ||
        decodeURIComponent(href.split('/').pop().split('?')[0]) ||
        'tone3000-model.nam';
      post({ type: 'url', url: href, name: name });
    }
  }, true);
})();
''';
