import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

class ComparisonResultDialog extends StatefulWidget {
  const ComparisonResultDialog({
    super.key,
    required this.firstName,
    required this.secondName,
    required this.response,
    this.firstImage,
    this.secondImage,
    this.firstImageError,
    this.secondImageError,
  });

  final String firstName;
  final String secondName;
  final dynamic response;
  final Uint8List? firstImage;
  final Uint8List? secondImage;
  final String? firstImageError;
  final String? secondImageError;

  @override
  State<ComparisonResultDialog> createState() => _ComparisonResultDialogState();
}

class _ComparisonResultDialogState extends State<ComparisonResultDialog> {
  late Future<Uint8List?> _pixelDiff;
  late Future<List<Uint8List?>> _previewImages;
  double _overlayOpacity = .5;
  bool _showPixelDiff = false;

  @override
  void initState() {
    super.initState();
    _previewImages = Future.wait([
      _firstPreviewImage(widget.firstImage),
      _firstPreviewImage(widget.secondImage),
    ]);
    _pixelDiff = _createPixelDiff();
  }

  Future<Uint8List?> _firstPreviewImage(Uint8List? bytes) async {
    if (bytes == null || !_isPdf(bytes)) return bytes;
    final info = await Printing.info();
    if (!info.canRaster) {
      throw StateError('PDF preview is not supported on this platform.');
    }
    await for (final page in Printing.raster(
      bytes,
      pages: const [0],
      dpi: 110,
    )) {
      return page.toPng();
    }
    return null;
  }

  List<dynamic> get _differences {
    final value = _findValue(widget.response, const {
      'differences',
      'differenceList',
      'changes',
      'diffs',
    });
    if (value is List) return value;
    if (value is Map<String, dynamic>) {
      return value.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .toList();
    }
    if (value is String && value.trim().isNotEmpty) return [value];
    return const [];
  }

  double? get _similarity {
    final value = _findValue(widget.response, const {
      'similarity',
      'similarityPercentage',
      'similarityPercent',
      'similarityScore',
      'percentage',
    });
    if (value is num) return value.toDouble();
    if (value is String) {
      final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value);
      if (match != null) return double.tryParse(match.group(0)!);
    }
    return null;
  }

  String get _similarityLabel {
    final score = _similarity;
    if (score == null) return 'Comparison complete';
    final label = score >= 100
        ? 'Identical'
        : score >= 80
        ? 'Similar'
        : 'Different';
    return '${score.toStringAsFixed(score == score.roundToDouble() ? 0 : 1)}% $label';
  }

  String get _statusLabel {
    final score = _similarity;
    if (score == null) {
      final status = _findValue(widget.response, const {
        'status',
        'result',
        'message',
      });
      return status?.toString() ?? 'Comparison completed';
    }
    if (score >= 100) return 'Files are identical';
    if (score >= 80) return 'Files are similar';
    return 'Files are different';
  }

  dynamic _findValue(dynamic value, Set<String> keys) {
    final normalizedKeys = keys.map(_normalize).toSet();
    if (value is Map<String, dynamic>) {
      for (final entry in value.entries) {
        if (normalizedKeys.contains(_normalize(entry.key))) {
          return entry.value;
        }
      }
      for (final nested in value.values) {
        final found = _findValue(nested, keys);
        if (found != null) return found;
      }
    } else if (value is List) {
      for (final nested in value) {
        final found = _findValue(nested, keys);
        if (found != null) return found;
      }
    }
    return null;
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<Uint8List?> _createPixelDiff() async {
    final previewImages = await _previewImages;
    final firstBytes = previewImages[0];
    final secondBytes = previewImages[1];
    if (firstBytes == null || secondBytes == null) return null;

    ui.Codec? firstCodec;
    ui.Codec? secondCodec;
    ui.Image? first;
    ui.Image? second;
    ui.ImmutableBuffer? pixelBuffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? diffCodec;
    ui.Image? diffImage;
    try {
      firstCodec = await ui.instantiateImageCodec(
        firstBytes,
        targetWidth: 1200,
      );
      first = (await firstCodec.getNextFrame()).image;
      final width = first.width;
      final height = first.height;
      secondCodec = await ui.instantiateImageCodec(
        secondBytes,
        targetWidth: width,
        targetHeight: height,
      );
      second = (await secondCodec.getNextFrame()).image;
      final firstData = await first.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final secondData = await second.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (firstData == null || secondData == null) {
        return null;
      }

      final firstPixels = firstData.buffer.asUint8List(
        firstData.offsetInBytes,
        firstData.lengthInBytes,
      );
      final secondPixels = secondData.buffer.asUint8List(
        secondData.offsetInBytes,
        secondData.lengthInBytes,
      );
      final result = Uint8List(width * height * 4);
      for (var index = 0; index < result.length; index += 4) {
        final difference = [
          (firstPixels[index] - secondPixels[index]).abs(),
          (firstPixels[index + 1] - secondPixels[index + 1]).abs(),
          (firstPixels[index + 2] - secondPixels[index + 2]).abs(),
        ].reduce(math.max);
        if (difference > 30) {
          result[index] = 255;
          result[index + 1] = 0;
          result[index + 2] = 0;
          result[index + 3] = 255;
        }
      }

      pixelBuffer = await ui.ImmutableBuffer.fromUint8List(result);
      descriptor = ui.ImageDescriptor.raw(
        pixelBuffer,
        width: width,
        height: height,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      diffCodec = await descriptor.instantiateCodec();
      diffImage = (await diffCodec.getNextFrame()).image;
      final png = await diffImage.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return null;
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } on Exception {
      return null;
    } finally {
      diffImage?.dispose();
      diffCodec?.dispose();
      descriptor?.dispose();
      pixelBuffer?.dispose();
      second?.dispose();
      secondCodec?.dispose();
      first?.dispose();
      firstCodec?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: math.min(media.width - 32, 1200),
        height: math.min(media.height - 32, 820),
        child: DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'File Compare',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    Chip(label: Text(_similarityLabel)),
                    IconButton(
                      tooltip: 'Close comparison',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              TabBar(
                tabs: [
                  const Tab(text: 'File Preview'),
                  Tab(
                    text: _differences.isEmpty
                        ? 'Differences'
                        : 'Differences (${_differences.length})',
                  ),
                  const Tab(text: 'Visual Diff'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _filePreview(),
                    _differencesView(),
                    _visualDiffView(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Text('Status: '),
                    Expanded(
                      child: Text(
                        _statusLabel,
                        style: TextStyle(
                          color: _similarity != null && _similarity! < 80
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.square, color: Colors.green, size: 12),
                    const Text(' Identical'),
                    const SizedBox(width: 8),
                    const Icon(Icons.square, color: Colors.amber, size: 12),
                    const Text(' Similar'),
                    const SizedBox(width: 8),
                    const Icon(Icons.square, color: Colors.red, size: 12),
                    const Text(' Different'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filePreview() => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 700;
      final first = _imagePanel(
        widget.firstName,
        widget.firstImage,
        widget.firstImageError,
      );
      final second = _imagePanel(
        widget.secondName,
        widget.secondImage,
        widget.secondImageError,
      );
      if (narrow) {
        return ListView(
          children: [
            SizedBox(height: constraints.maxHeight / 2, child: first),
            const Divider(height: 1),
            SizedBox(height: constraints.maxHeight / 2, child: second),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: first),
          const VerticalDivider(width: 2, thickness: 2),
          Expanded(child: second),
        ],
      );
    },
  );

  Widget _imagePanel(String name, Uint8List? bytes, String? error) =>
      _DocumentFilePreview(name: name, bytes: bytes, error: error);

  Widget _differencesView() {
    final differences = _differences;
    if (differences.isEmpty) {
      return const Center(child: Text('No difference details were returned.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: differences.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final value = differences[index];
        final text = value is Map<String, dynamic>
            ? value.entries
                  .map((entry) => '${entry.key}: ${entry.value}')
                  .join('\n')
            : value.toString();
        return ListTile(
          leading: const Icon(Icons.compare_arrows),
          title: Text(text),
        );
      },
    );
  }

  Widget _visualDiffView() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${widget.firstName}  vs  ${widget.secondName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Overlay')),
                ButtonSegment(value: true, label: Text('Pixel Diff')),
              ],
              selected: {_showPixelDiff},
              onSelectionChanged: (selection) {
                setState(() => _showPixelDiff = selection.first);
              },
            ),
          ],
        ),
      ),
      if (!_showPixelDiff)
        Row(
          children: [
            Expanded(child: Text(widget.firstName, textAlign: TextAlign.right)),
            Expanded(
              flex: 2,
              child: Slider(
                value: _overlayOpacity,
                onChanged: (value) => setState(() => _overlayOpacity = value),
              ),
            ),
            Expanded(child: Text(widget.secondName)),
          ],
        ),
      Expanded(
        child: Center(
          child: _showPixelDiff
              ? FutureBuilder<Uint8List?>(
                  future: _pixelDiff,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const CircularProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return Text(
                        'Could not create pixel differences: ${snapshot.error}',
                        textAlign: TextAlign.center,
                      );
                    }
                    final bytes = snapshot.data;
                    return bytes == null
                        ? Text(
                            widget.firstImage == null ||
                                    widget.secondImage == null
                                ? 'Both files need image previews.'
                                : 'Could not generate a pixel difference from these files.',
                          )
                        : Image.memory(bytes, fit: BoxFit.contain);
                  },
                )
              : _overlayView(),
        ),
      ),
    ],
  );

  Widget _overlayView() {
    return FutureBuilder<List<Uint8List?>>(
      future: _previewImages,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CircularProgressIndicator();
        }
        if (snapshot.hasError) {
          return Text(
            'Could not render file previews: ${snapshot.error}',
            textAlign: TextAlign.center,
          );
        }
        final images = snapshot.data;
        final first = images?[0];
        final second = images?[1];
        if (first == null || second == null) {
          return const Text('Both files need previews.');
        }
        return InteractiveViewer(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Image.memory(first, fit: BoxFit.contain),
              Opacity(opacity: _overlayOpacity, child: Image.memory(second)),
            ],
          ),
        );
      },
    );
  }
}

bool _isPdf(Uint8List bytes) =>
    bytes.length >= 5 && String.fromCharCodes(bytes.take(5)) == '%PDF-';

class _DocumentFilePreview extends StatefulWidget {
  const _DocumentFilePreview({
    required this.name,
    required this.bytes,
    required this.error,
  });

  final String name;
  final Uint8List? bytes;
  final String? error;

  @override
  State<_DocumentFilePreview> createState() => _DocumentFilePreviewState();
}

class _DocumentFilePreviewState extends State<_DocumentFilePreview> {
  late Future<List<Uint8List>> _pdfPages;

  bool get _hasPdf => widget.bytes != null && _isPdf(widget.bytes!);

  @override
  void initState() {
    super.initState();
    _pdfPages = _renderPdf();
  }

  @override
  void didUpdateWidget(covariant _DocumentFilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      _pdfPages = _renderPdf();
    }
  }

  Future<List<Uint8List>> _renderPdf() async {
    final bytes = widget.bytes;
    if (bytes == null || !_isPdf(bytes)) return const [];
    final info = await Printing.info();
    if (!info.canRaster) {
      throw StateError('PDF preview is not supported on this platform.');
    }
    final pages = <Uint8List>[];
    await for (final page in Printing.raster(bytes, dpi: 110)) {
      pages.add(await page.toPng());
    }
    if (pages.isEmpty) {
      throw StateError('The PDF did not contain any pages.');
    }
    return pages;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      Expanded(child: _previewBody()),
    ],
  );

  Widget _previewBody() {
    final bytes = widget.bytes;
    if (bytes == null) {
      return Center(
        child: Text(
          widget.error ?? 'Preview is unavailable for this selection.',
        ),
      );
    }
    if (!_hasPdf) {
      return Center(
        child: InteractiveViewer(
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Text('Could not display this file preview.'),
          ),
        ),
      );
    }
    return FutureBuilder<List<Uint8List>>(
      future: _pdfPages,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Could not render this PDF: ${snapshot.error}',
              textAlign: TextAlign.center,
            ),
          );
        }
        final pages = snapshot.data ?? const <Uint8List>[];
        return ListView.builder(
          itemCount: pages.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.all(8),
            child: InteractiveViewer(
              child: Image.memory(pages[index], fit: BoxFit.contain),
            ),
          ),
        );
      },
    );
  }
}
