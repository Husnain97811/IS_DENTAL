import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// A plain 1080×1080 PNG for the "Send test post" button — flat colours, so
/// it stays small (well under the 4 MB limit) and needs no file picker.
Future<Uint8List> buildTestPostImage(String clinicName) async {
  const size = 1080.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));

  canvas.drawRect(
    const Rect.fromLTWH(0, 0, size, size),
    Paint()..color = const Color(0xFF12324A),
  );
  canvas.drawCircle(
    const Offset(size / 2, 380),
    150,
    Paint()..color = const Color(0xFF14B8A6),
  );
  canvas.drawCircle(
    const Offset(size / 2, 380),
    92,
    Paint()..color = const Color(0xFF12324A),
  );

  void line(String s, double y, double fontSize, FontWeight weight, Color c) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize, fontWeight: weight, color: c),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: size - 160);
    tp.paint(canvas, Offset((size - tp.width) / 2, y));
  }

  line(
    clinicName.isEmpty ? 'DentOS' : clinicName,
    600,
    64,
    FontWeight.w700,
    Colors.white,
  );
  line(
    'Test post from DentOS',
    720,
    44,
    FontWeight.w500,
    const Color(0xFF99F6E4),
  );
  line('Please ignore', 800, 36, FontWeight.w400, const Color(0xFF94A3B8));

  final image = await recorder.endRecording().toImage(
    size.toInt(),
    size.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
