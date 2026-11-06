import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/diary_repository.dart';
import 'services/drive_service.dart';
import 'services/image_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final repo = DiaryRepository();
  await repo.init();
  await ImageStore.instance.init();
  final drive = DriveService();
  await drive.init();
  runApp(HibiDiaryApp(repo: repo, drive: drive));
}

class HibiDiaryApp extends StatelessWidget {
  final DiaryRepository repo;
  final DriveService drive;
  const HibiDiaryApp({super.key, required this.repo, required this.drive});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: repo),
        ChangeNotifierProvider.value(value: drive),
      ],
      child: MaterialApp(
        title: '日々の記録帳',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ja'),
        supportedLocales: const [Locale('ja'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const HomeScreen(),
      ),
    );
  }
}
