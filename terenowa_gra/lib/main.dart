
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';

import 'login_screen.dart';
import 'auth_service.dart';
import 'friends_screen.dart';
import 'ranking_screen.dart';
import 'profile_screen.dart';
import 'notification_service.dart';

part 'local_storage.dart';
part 'app_startup.dart';
part 'activity_screen.dart';
part 'cluster_thumbnail_painter.dart';

void main() {
  runApp(const TerenowaGra());
}

class TerenowaGra extends StatelessWidget {
  const TerenowaGra({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: NotificationService.messengerKey,
      title: 'Terenowa Gra',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const StartAplikacji(),
    );
  }
}
