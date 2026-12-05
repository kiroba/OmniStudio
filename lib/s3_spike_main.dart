// S3.0 spike entrypoint: opens the flutter_scene spike scene directly so a
// device build can prove (or disprove) rendering. Built only by s3-spike.yml
// with `-t lib/s3_spike_main.dart`; the normal app (lib/main.dart) is untouched.
import 'package:flutter/material.dart';

import 's3_spike.dart';

void main() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'S3.0 spike',
      home: Scaffold(body: SafeArea(child: S3SpikeSceneView())),
    ),
  );
}
