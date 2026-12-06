import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/photo_hash.dart';
import '../../data/product_repository.dart';
import '../../data/purchase_repository.dart';
import '../../data/supplier_repository.dart';
import 'scanned_bills_page.dart';
import '../../scan/product_match.dart';
import 'review_page.dart';

/// Phase 1 test screen: pick, crop, read, and show "What was read".
class ScanDumpPage extends StatefulWidget {
  const ScanDumpPage({super.key, required this.products});
  final ProductRepository products;

  @override
  State<ScanDumpPage> createState() => _ScanDumpPageState();
}

class _ScanDumpPageState extends State<ScanDumpPage> {
  bool _busy = false;
  String? _dump;
  String? _error;

  Future<void> _review() async {
    final list = await widget.products.watchAll().first;
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewPage(
          dump: _dump!,
          products: [for (final p in list) MatchCandidate(p.id, p.name)],
          suppliers: SupplierRepository(widget.products.database),
          purchases: PurchaseRepository(widget.products.database),
        ),
      ),
    );
  }

  Future<void> _run(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // No maxWidth/quality: full resolution.
      final picked = await ImagePicker().pickImage(source: source);
      if (picked == null) return;
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 100,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop to the item table',
            lockAspectRatio: false,
            initAspectRatio: CropAspectRatioPreset.original,
          ),
        ],
      );
      if (cropped == null) return;
      final bytes = await File(cropped.path).readAsBytes();
      final hash = photoHash(bytes);
      final recognizer =
          TextRecognizer(script: TextRecognitionScript.latin);
      final RecognizedText text;
      try {
        text = await recognizer.processImage(InputImage.fromFilePath(cropped.path));
      } finally {
        await recognizer.close();
      }
      final b = StringBuffer()
        ..writeln('photo_hash: $hash')
        ..writeln('bytes: ${bytes.length}')
        ..writeln('format: L left,top,right,bottom | text   (E = word)');
      for (final block in text.blocks) {
        for (final l in block.lines) {
          final r = l.boundingBox;
          b.writeln('L ${r.left.round()},${r.top.round()},'
              '${r.right.round()},${r.bottom.round()} | ${l.text}');
          for (final e in l.elements) {
            final q = e.boundingBox;
            b.writeln('  E ${q.left.round()},${q.top.round()},'
                '${q.right.round()},${q.bottom.round()} | ${e.text}');
          }
        }
      }
      if (mounted) setState(() => _dump = b.toString());
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read the photo: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan bill (test)'),
        actions: [
          IconButton(
            tooltip: 'Scanned bills',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ScannedBillsPage(
                    purchases: PurchaseRepository(widget.products.database)),
              ),
            ),
          ),
        ],
      ),
      body: kIsWeb
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Scanning works on the phone app only.'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : () => _run(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _run(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                if (_dump != null) ...[
                  Row(
                    children: [
                      Text('What was read',
                          style: Theme.of(context).textTheme.titleMedium),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: _dump!));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Copied')));
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy'),
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: _review,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Review lines'),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(_dump!,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 11)),
                ],
              ],
            ),
    );
  }
}
