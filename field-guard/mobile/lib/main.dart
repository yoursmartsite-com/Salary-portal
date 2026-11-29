import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const FieldGuardApp());
}

class FieldGuardApp extends StatelessWidget {
  const FieldGuardApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FIELD GUARD',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      colorScheme: const ColorScheme.dark(primary: Color(0xFFD7A84B), secondary: Color(0xFFD7A84B)),
      scaffoldBackgroundColor: const Color(0xFF081018)),
    home: const WorkerTrackingPage());
}

class WorkerTrackingPage extends StatefulWidget {
  const WorkerTrackingPage({super.key});
  @override
  State<WorkerTrackingPage> createState() => _WorkerTrackingPageState();
}

class _WorkerTrackingPageState extends State<WorkerTrackingPage> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  User? _user;
  Map<String, dynamic>? _employee;
  String _message = 'سجّل الدخول بالكود الوظيفي وكلمة المرور';
  bool _busy = false, _tracking = false;
  DateTime? _lastUpdate;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<void> _login() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(code)) {
      setState(() => _message = 'الكود الوظيفي لازم يكون 4 أرقام');
      return;
    }
    setState(() { _busy = true; _message = 'جارٍ التحقق من بيانات الدخول…'; });
    try {
      final mapping = await _db.collection('worker_codes').doc(code).get();
      if (!mapping.exists) throw Exception('الكود الوظيفي غير صحيح');
      final email = (mapping.data()?['email'] ?? 'fg$code@fieldguard.local').toString();
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: _password.text);
      final employeeDoc = await _db.collection('employees').doc(credential.user!.uid).get();
      final employee = employeeDoc.data();
      if (employee == null || employee['active'] != true) {
        await FirebaseAuth.instance.signOut();
        throw Exception('الحساب غير نشط. راجع المشرف');
      }
      _user = credential.user;
      _employee = employee;
      _watchAttendance();
      setState(() => _message = 'تم تسجيل الدخول. يبدأ التتبع تلقائياً بعد تسجيل الحضور.');
    } on FirebaseAuthException catch (e) {
      setState(() => _message = e.code == 'wrong-password' || e.code == 'invalid-credential'
          ? 'الكود أو كلمة المرور غير صحيحة' : 'تعذر تسجيل الدخول: ${e.message ?? e.code}');
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _watchAttendance() {
    _attendanceSub?.cancel();
    _attendanceSub = _db.collection('attendance').where('employeeId', isEqualTo: _user!.uid)
      .snapshots().listen((snapshot) {
        final rows = snapshot.docs.map((d) => d.data()).toList()
          ..sort((a, b) => _eventTime(b).compareTo(_eventTime(a)));
        if (rows.isEmpty) { _stopTracking(); return; }
        if (rows.first['type'] == 'حضور') {
          _startTracking();
        } else if (rows.first['type'] == 'انصراف') {
          _stopTracking();
        }
      }, onError: (e) {
        if (mounted) setState(() => _message = 'تعذر متابعة حالة الحضور: $e');
      });
  }

  DateTime _eventTime(Map<String, dynamic> row) {
    final raw = row['clientTime'];
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime(2000);
    final stamp = row['createdAt'];
    if (stamp is Timestamp) return stamp.toDate();
    return DateTime(2000);
  }

  Future<void> _startTracking() async {
    if (_tracking || _user == null) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (mounted) setState(() => _message = 'فعّل خدمة الموقع GPS لبدء متابعة الوردية');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      if (mounted) setState(() => _message = 'اسمح للتطبيق باستخدام الموقع حتى يبدأ التتبع');
      return;
    }
    if (permission == LocationPermission.whileInUse) permission = await Geolocator.requestPermission();
    if (permission != LocationPermission.always) {
      if (mounted) setState(() => _message = 'للتتبع في الخلفية اختر إذن الموقع "السماح طوال الوقت / Always"');
      await Geolocator.openAppSettings();
      return;
    }

    final settings = Platform.isAndroid
      ? AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
          intervalDuration: const Duration(seconds: 30),
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'FIELD GUARD — متابعة الوردية',
            notificationText: 'يتم تسجيل موقعك أثناء الوردية. يتوقف عند تسجيل الانصراف.',
            notificationChannelName: 'متابعة موقع العمل',
            enableWakeLock: true,
            setOngoing: true))
      : AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
          activityType: ActivityType.otherNavigation,
          allowBackgroundLocationUpdates: true,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true);

    _tracking = true;
    if (mounted) setState(() => _message = 'التتبع نشط أثناء الوردية');
    _positionSub = Geolocator.getPositionStream(locationSettings: settings).listen(_savePosition,
      onError: (e) { if (mounted) setState(() => _message = 'مشكلة في تحديث الموقع: $e'); });
  }

  Future<void> _savePosition(Position p) async {
    final user = _user, employee = _employee;
    if (user == null || employee == null) return;
    final now = DateTime.now();
    final data = <String, dynamic>{
      'employeeId': user.uid,
      'employeeName': employee['name'] ?? '',
      'managerUid': employee['managerUid'],
      'latitude': p.latitude, 'longitude': p.longitude,
      'accuracyMeters': p.accuracy, 'speedMetersPerSecond': p.speed, 'heading': p.heading,
      'clientTime': now.toUtc().toIso8601String(),
      'platform': Platform.isIOS ? 'ios' : 'android',
      'tracking': true, 'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      await _db.collection('worker_locations').doc(user.uid).set(data, SetOptions(merge: true));
      await _db.collection('location_history').doc(user.uid).collection('points')
        .doc(now.millisecondsSinceEpoch.toString()).set(data);
      if (mounted) setState(() {
        _lastUpdate = now;
        _message = 'التتبع نشط • آخر تحديث ${TimeOfDay.fromDateTime(now).format(context)}';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر حفظ الموقع. راجع اتصال الإنترنت والصلاحيات.');
    }
  }

  Future<void> _stopTracking() async {
    await _positionSub?.cancel();
    _positionSub = null;
    if (_tracking && _user != null) {
      try {
        await _db.collection('worker_locations').doc(_user!.uid).set({
          'tracking': false, 'stoppedAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()
        }, SetOptions(merge: true));
      } catch (_) {}
    }
    _tracking = false;
    if (mounted) setState(() => _message = 'التتبع متوقف — لا توجد وردية نشطة');
  }

  Future<void> _logout() async {
    await _stopTracking();
    await _attendanceSub?.cancel();
    await FirebaseAuth.instance.signOut();
    if (mounted) setState(() { _user = null; _employee = null; _lastUpdate = null; _message = 'تم تسجيل الخروج'; });
  }

  @override
  void dispose() {
    _positionSub?.cancel(); _attendanceSub?.cancel(); _code.dispose(); _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = _user != null;
    return Scaffold(
      appBar: AppBar(title: const Text('FIELD GUARD'),
        actions: [if (loggedIn) IconButton(onPressed: _logout, icon: const Icon(Icons.logout))]),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(padding: const EdgeInsets.all(22), children: [
          const Icon(Icons.location_searching, size: 64, color: Color(0xFFD7A84B)),
          const SizedBox(height: 18),
          Text(loggedIn ? 'أهلاً ${_employee?['name'] ?? 'بك'}' : 'دخول العامل',
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 22),
          if (!loggedIn) ...[
            TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 4,
              decoration: const InputDecoration(labelText: 'الكود الوظيفي (4 أرقام)')),
            TextField(controller: _password, obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة المرور')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _login,
              child: Text(_busy ? 'جارٍ الدخول…' : 'تسجيل الدخول')),
          ] else ...[
            Card(child: ListTile(
              leading: Icon(_tracking ? Icons.gps_fixed : Icons.gps_off,
                color: _tracking ? Colors.greenAccent : Colors.orangeAccent),
              title: Text(_tracking ? 'التتبع نشط' : 'التتبع متوقف'),
              subtitle: Text(_lastUpdate == null ? 'بانتظار أول تحديث موقع' : 'آخر تحديث: ${_lastUpdate!.toLocal()}'))),
            const Text('يبدأ التتبع عند تسجيل الحضور من بوابة العامل، ويتوقف بعد تسجيل الانصراف.'),
          ],
          const SizedBox(height: 18),
          Text(_message, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFE3C47C))),
          const SizedBox(height: 12),
          const Text('يظهر إشعار واضح أثناء تتبع الموقع. يمكن إيقاف التتبع بتسجيل الانصراف أو تسجيل الخروج. استمرار التحديث بالخلفية يعتمد على أذونات الجهاز وإعدادات توفير الطاقة والاتصال.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 12)),
        ]))),
    );
  }
}
