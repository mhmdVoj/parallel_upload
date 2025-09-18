import 'dart:io';

import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parallel_upload/src/screens/home_page.dart';
import 'package:parallel_upload/src/screens/login_page.dar.dart';
import 'package:parallel_upload/src/screens/splash_page.dart';
import 'package:parallel_upload/src/screens/verify_page.dart';

class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await bd.FileDownloader().trackTasks();

  bd.FileDownloader().configureNotification(
    running: const bd.TaskNotification('Uploading', 'file: {filename}'),
    complete: const bd.TaskNotification('Upload finished', 'file: {filename}'),
    progressBar: true,
  );

  final perm = await bd.FileDownloader().permissions.status(
        bd.PermissionType.notifications,
      );
  if (perm != bd.PermissionStatus.granted) {
    await bd.FileDownloader().permissions.request(
          bd.PermissionType.notifications,
        );
  }

  bd.FileDownloader().start();
  HttpOverrides.global = MyHttpOverrides();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

    return MaterialApp(
      title: 'Festify Test',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5C6BC0)),
        useMaterial3: true,
      ),
      debugShowCheckedModeBanner: false,
      initialRoute: SplashPage.routeName,
      routes: {
        SplashPage.routeName: (_) => const SplashPage(),
        LoginPage.routeName: (_) => const LoginPage(),
        HomePage.routeName: (_) => const HomePage(),
        VerifyPage.routeName: (_) => const VerifyPage(),
      },
    );
  }
}
