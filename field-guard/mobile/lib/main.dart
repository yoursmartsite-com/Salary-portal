import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'firebase_options.dart';

// Set this to the deployed field-guard-password-admin Cloudflare Worker URL.
const String fieldGuardApiUrl = '';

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
    theme: ThemeData.light(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F3D5E), brightness: Brightness.light),
      scaffoldBackgroundColor: const Color(0xFFF4F6F9),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0F3D5E),
        foregroundColor: Colors.white,
        elevation: 2,
        centerTitle: false),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        margin: const EdgeInsets.symmetric(vertical: 7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE2E8F0)))),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: const TextStyle(color: Color(0xFF64748B)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF0F3D5E), width: 1.5))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF0F3D5E), foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13))),
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: const Color(0xFF1E293B), displayColor: const Color(0xFF0F3D5E))),
    home: const WorkerTrackingPage());
}

class WorkerTrackingPage extends StatefulWidget {
  const WorkerTrackingPage({super.key});
  @override
  State<WorkerTrackingPage> createState() => _WorkerTrackingPageState();
}

class _WorkerTrackingPageState extends State<WorkerTrackingPage> with WidgetsBindingObserver {
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _nationalId = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _activationMode = false;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  User? _user;
  Map<String, dynamic>? _employee;
  String _message = 'سجّل الدخول بالكود الوظيفي وكلمة المرور';
  bool _busy = false, _tracking = false, _checkedIn = false;
  DateTime? _lastUpdate;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final existing = FirebaseAuth.instance.currentUser;
    if (existing == null) return;
    try {
      final doc = await _db.collection('employees').doc(existing.uid).get();
      final employee = doc.data();
      if (employee == null || employee['active'] != true) {
        await FirebaseAuth.instance.signOut();
        return;
      }
      _user = existing;
      _employee = employee;
      if (mounted) setState(() => _message = 'تم استعادة جلسة العامل');
      _watchAttendance();
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر استعادة الجلسة. سجّل الدخول مرة أخرى.');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _user != null && _checkedIn && !_tracking) {
      _startTracking();
    }
  }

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

  Future<void> _activate() async {
    if (_busy) return;
    final nationalId = _nationalId.text.trim();
    final password = _password.text;
    if (!RegExp(r'^\d{14} => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  void _watchAttendance() {
    _attendanceSub?.cancel();
    _attendanceSub = _db.collection('attendance').where('employeeId', isEqualTo: _user!.uid)
      .snapshots().listen((snapshot) {
        final today = _dayKey(DateTime.now());
        final rows = snapshot.docs.map((d) => d.data()).where((r) => r['dayKey'] == today).toList()
          ..sort((a, b) => _eventTime(b).compareTo(_eventTime(a)));
        final checkedIn = rows.isNotEmpty && rows.first['type'] == 'حضور';
        if (mounted) setState(() => _checkedIn = checkedIn);
        if (checkedIn) {
          _startTracking();
        } else {
          _stopTracking();
        }
      }, onError: (e) {
        if (mounted) setState(() => _message = 'تعذر متابعة حالة الحضور: $e');
      });
  }

  Future<void> _submitAttendance(String type) async {
    if (_user == null || _employee == null || _busy) return;
    if (type == 'حضور' && _checkedIn) {
      setState(() => _message = 'أنت مسجل حضورك بالفعل اليوم');
      return;
    }
    if (type == 'انصراف' && !_checkedIn) {
      setState(() => _message = 'سجّل الحضور أولاً قبل الانصراف');
      return;
    }
    setState(() { _busy = true; _message = 'افتح الكاميرا والتقط صورة مباشرة…'; });
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera, maxWidth: 1100, maxHeight: 1100, imageQuality: 55);
      if (photo == null) throw Exception('لم يتم التقاط صورة. أعد المحاولة');
      final bytes = await photo.readAsBytes();
      final photoData = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (photoData.length >= 650000) throw Exception('حجم الصورة كبير. أعد التصوير بإضاءة جيدة');

      final managerUid = (_employee!['managerUid'] ?? '').toString();
      final settingsId = managerUid.isNotEmpty ? 'manager_$managerUid' : 'club';
      var settings = await _db.collection('settings').doc(settingsId).get();
      if (!settings.exists && settingsId != 'club') settings = await _db.collection('settings').doc('club').get();
      final venue = settings.data() ?? <String, dynamic>{};
      final venueLat = double.tryParse('${venue['lat'] ?? ''}');
      final venueLng = double.tryParse('${venue['lng'] ?? ''}');
      if (venueLat == null || venueLng == null || venueLat == 0 || venueLng == 0) {
        throw Exception('المشرف لم يحدد موقع الملعب بعد');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('اسمح للتطبيق باستخدام الموقع لتسجيل الحركة');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      final distance = Geolocator.distanceBetween(
        venueLat, venueLng, position.latitude, position.longitude).round();
      final radius = (double.tryParse('${venue['radius'] ?? ''}') ?? 150).clamp(30, 10000).toDouble();
      final now = DateTime.now();
      final employeeName = (_employee!['name'] ?? 'العامل').toString();
      final id = '${_user!.uid}_${now.millisecondsSinceEpoch}';
      await _db.collection('attendance').doc(id).set({
        'employeeId': _user!.uid,
        'employeeName': employeeName,
        'worker': employeeName,
        'type': type,
        'timeLabel': now.toString(),
        'dayKey': _dayKey(now),
        'clientTime': now.toIso8601String(),
        'latitude': position.latitude,
        'longitude': position.longitude,
        'distanceMeters': distance,
        'locationStatus': distance > radius ? 'outside' : 'inside',
        'outsideRadius': distance > radius,
        'allowedRadiusMeters': radius,
        'penaltyStatus': 'pending_review',
        'managerUid': _employee!['managerUid'],
        'photoData': photoData,
        'photoMime': 'image/jpeg',
        'photoCapturedAt': now.toIso8601String(),
        'captureMethod': 'live-camera',
      });
      if (type == 'حضور') {
        setState(() { _checkedIn = true; _message = 'تم تسجيل الحضور. يبدأ تتبع الموقع الآن.'; });
        await _startTracking();
      } else {
        await _stopTracking();
        if (mounted) setState(() { _checkedIn = false; _message = 'تم تسجيل الانصراف وإيقاف تتبع الموقع.'; });
      }
    } catch (e) {
      if (mounted) setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
    _tracking = true;
    if (!await Geolocator.isLocationServiceEnabled()) {
      _tracking = false;
      if (mounted) setState(() => _message = 'فعّل خدمة الموقع GPS لبدء متابعة الوردية');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      _tracking = false;
      if (mounted) setState(() => _message = 'اسمح للتطبيق باستخدام الموقع حتى يبدأ التتبع');
      return;
    }
    if (permission == LocationPermission.whileInUse) permission = await Geolocator.requestPermission();
    if (permission != LocationPermission.always) {
      _tracking = false;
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

    if (mounted) setState(() => _message = 'التتبع نشط أثناء الوردية');
    _positionSub = Geolocator.getPositionStream(locationSettings: settings).listen(_savePosition,
      onError: (e) { _tracking = false; if (mounted) setState(() => _message = 'مشكلة في تحديث الموقع: $e'); });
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
    WidgetsBinding.instance.removeObserver(this);
    _positionSub?.cancel(); _attendanceSub?.cancel(); _code.dispose(); _password.dispose(); _nationalId.dispose(); _confirmPassword.dispose();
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
            if (_activationMode) ...[
              TextField(controller: _nationalId, keyboardType: TextInputType.number, maxLength: 14,
                decoration: const InputDecoration(labelText: 'الرقم القومي المسجل عند المشرف')),
              TextField(controller: _password, obscureText: true,
                decoration: const InputDecoration(labelText: 'إنشاء كلمة المرور (6 أحرف على الأقل)')),
              TextField(controller: _confirmPassword, obscureText: true,
                decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور')),
              const SizedBox(height: 12),
              FilledButton(onPressed: _busy ? null : _activate,
                child: Text(_busy ? 'جارٍ التفعيل…' : 'تفعيل الحساب')),
              TextButton(onPressed: _busy ? null : () => setState(() { _activationMode = false; _message = 'سجّل الدخول بالكود الوظيفي وكلمة المرور'; }),
                child: const Text('العودة لتسجيل الدخول')),
            ] else ...[
              TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 4,
                decoration: const InputDecoration(labelText: 'الكود الوظيفي (4 أرقام)')),
              TextField(controller: _password, obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور')),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _login,
                child: Text(_busy ? 'جارٍ الدخول…' : 'تسجيل الدخول')),
              TextButton(onPressed: _busy ? null : () => setState(() { _activationMode = true; _message = 'اكتب الرقم القومي الذي سجله المشرف، ثم أنشئ كلمة المرور'; }),
                child: const Text('أول مرة؟ إنشاء كلمة المرور بالرقم القومي')),
            ],
          ] else ...[
            Card(child: ListTile(
              leading: Icon(_tracking ? Icons.gps_fixed : Icons.gps_off,
                color: _tracking ? Colors.greenAccent : Colors.orangeAccent),
              title: Text(_tracking ? 'التتبع نشط' : 'التتبع متوقف'),
              subtitle: Text(_lastUpdate == null ? 'بانتظار أول تحديث موقع' : 'آخر تحديث: ${_lastUpdate!.toLocal()}'))),
            Card(child: ListTile(
              leading: Icon(_checkedIn ? Icons.work : Icons.work_off),
              title: Text(_checkedIn ? 'أنت داخل الوردية' : 'لم تسجل الحضور اليوم'),
              subtitle: const Text('التتبع يبدأ بعد الحضور ويتوقف بعد الانصراف'))),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || _checkedIn ? null : () => _submitAttendance('حضور'),
              icon: const Icon(Icons.camera_alt), label: Text(_busy ? 'جارٍ التنفيذ…' : 'تصوير وتسجيل الحضور')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy || !_checkedIn ? null : () => _submitAttendance('انصراف'),
              icon: const Icon(Icons.logout), label: const Text('تصوير وتسجيل الانصراف')),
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
).hasMatch(nationalId)) {
      setState(() => _message = 'الرقم القومي يجب أن يتكون من 14 رقمًا');
      return;
    }
    if (password.length < 6 || password != _confirmPassword.text) {
      setState(() => _message = 'اكتب كلمة مرور 6 أحرف على الأقل وأكدها بشكل صحيح');
      return;
    }
    if (fieldGuardApiUrl.isEmpty) {
      setState(() => _message = 'خدمة التفعيل لم تُربط بعد. يلزم نشر خادم FIELD GUARD وإضافة رابطه.');
      return;
    }
    setState(() { _busy = true; _message = 'جارٍ التحقق من الرقم القومي وتفعيل الحساب…'; });
    HttpClient? client;
    try {
      client = HttpClient();
      final request = await client.postUrl(Uri.parse(fieldGuardApiUrl));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'action': 'activateWorker', 'nationalId': nationalId, 'password': password}));
      final response = await request.close();
      final payload = jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(payload['message'] ?? 'تعذر تفعيل الحساب');
      }
      _code.text = (payload['workerCode'] ?? '').toString();
      _password.clear();
      _confirmPassword.clear();
      setState(() {
        _activationMode = false;
        _message = 'تم تفعيل الحساب. سجّل الدخول الآن بالكود الوظيفي وكلمة المرور التي أنشأتها.';
      });
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      client?.close(force: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  String _dayKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  void _watchAttendance() {
    _attendanceSub?.cancel();
    _attendanceSub = _db.collection('attendance').where('employeeId', isEqualTo: _user!.uid)
      .snapshots().listen((snapshot) {
        final today = _dayKey(DateTime.now());
        final rows = snapshot.docs.map((d) => d.data()).where((r) => r['dayKey'] == today).toList()
          ..sort((a, b) => _eventTime(b).compareTo(_eventTime(a)));
        final checkedIn = rows.isNotEmpty && rows.first['type'] == 'حضور';
        if (mounted) setState(() => _checkedIn = checkedIn);
        if (checkedIn) {
          _startTracking();
        } else {
          _stopTracking();
        }
      }, onError: (e) {
        if (mounted) setState(() => _message = 'تعذر متابعة حالة الحضور: $e');
      });
  }

  Future<void> _submitAttendance(String type) async {
    if (_user == null || _employee == null || _busy) return;
    if (type == 'حضور' && _checkedIn) {
      setState(() => _message = 'أنت مسجل حضورك بالفعل اليوم');
      return;
    }
    if (type == 'انصراف' && !_checkedIn) {
      setState(() => _message = 'سجّل الحضور أولاً قبل الانصراف');
      return;
    }
    setState(() { _busy = true; _message = 'افتح الكاميرا والتقط صورة مباشرة…'; });
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera, maxWidth: 1100, maxHeight: 1100, imageQuality: 55);
      if (photo == null) throw Exception('لم يتم التقاط صورة. أعد المحاولة');
      final bytes = await photo.readAsBytes();
      final photoData = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      if (photoData.length >= 650000) throw Exception('حجم الصورة كبير. أعد التصوير بإضاءة جيدة');

      final managerUid = (_employee!['managerUid'] ?? '').toString();
      final settingsId = managerUid.isNotEmpty ? 'manager_$managerUid' : 'club';
      var settings = await _db.collection('settings').doc(settingsId).get();
      if (!settings.exists && settingsId != 'club') settings = await _db.collection('settings').doc('club').get();
      final venue = settings.data() ?? <String, dynamic>{};
      final venueLat = double.tryParse('${venue['lat'] ?? ''}');
      final venueLng = double.tryParse('${venue['lng'] ?? ''}');
      if (venueLat == null || venueLng == null || venueLat == 0 || venueLng == 0) {
        throw Exception('المشرف لم يحدد موقع الملعب بعد');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('اسمح للتطبيق باستخدام الموقع لتسجيل الحركة');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      final distance = Geolocator.distanceBetween(
        venueLat, venueLng, position.latitude, position.longitude).round();
      final radius = (double.tryParse('${venue['radius'] ?? ''}') ?? 150).clamp(30, 10000).toDouble();
      final now = DateTime.now();
      final employeeName = (_employee!['name'] ?? 'العامل').toString();
      final id = '${_user!.uid}_${now.millisecondsSinceEpoch}';
      await _db.collection('attendance').doc(id).set({
        'employeeId': _user!.uid,
        'employeeName': employeeName,
        'worker': employeeName,
        'type': type,
        'timeLabel': now.toString(),
        'dayKey': _dayKey(now),
        'clientTime': now.toIso8601String(),
        'latitude': position.latitude,
        'longitude': position.longitude,
        'distanceMeters': distance,
        'locationStatus': distance > radius ? 'outside' : 'inside',
        'outsideRadius': distance > radius,
        'allowedRadiusMeters': radius,
        'penaltyStatus': 'pending_review',
        'managerUid': _employee!['managerUid'],
        'photoData': photoData,
        'photoMime': 'image/jpeg',
        'photoCapturedAt': now.toIso8601String(),
        'captureMethod': 'live-camera',
      });
      if (type == 'حضور') {
        setState(() { _checkedIn = true; _message = 'تم تسجيل الحضور. يبدأ تتبع الموقع الآن.'; });
        await _startTracking();
      } else {
        await _stopTracking();
        if (mounted) setState(() { _checkedIn = false; _message = 'تم تسجيل الانصراف وإيقاف تتبع الموقع.'; });
      }
    } catch (e) {
      if (mounted) setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
    _tracking = true;
    if (!await Geolocator.isLocationServiceEnabled()) {
      _tracking = false;
      if (mounted) setState(() => _message = 'فعّل خدمة الموقع GPS لبدء متابعة الوردية');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      _tracking = false;
      if (mounted) setState(() => _message = 'اسمح للتطبيق باستخدام الموقع حتى يبدأ التتبع');
      return;
    }
    if (permission == LocationPermission.whileInUse) permission = await Geolocator.requestPermission();
    if (permission != LocationPermission.always) {
      _tracking = false;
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

    if (mounted) setState(() => _message = 'التتبع نشط أثناء الوردية');
    _positionSub = Geolocator.getPositionStream(locationSettings: settings).listen(_savePosition,
      onError: (e) { _tracking = false; if (mounted) setState(() => _message = 'مشكلة في تحديث الموقع: $e'); });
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
    WidgetsBinding.instance.removeObserver(this);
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
            Card(child: ListTile(
              leading: Icon(_checkedIn ? Icons.work : Icons.work_off),
              title: Text(_checkedIn ? 'أنت داخل الوردية' : 'لم تسجل الحضور اليوم'),
              subtitle: const Text('التتبع يبدأ بعد الحضور ويتوقف بعد الانصراف'))),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || _checkedIn ? null : () => _submitAttendance('حضور'),
              icon: const Icon(Icons.camera_alt), label: Text(_busy ? 'جارٍ التنفيذ…' : 'تصوير وتسجيل الحضور')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy || !_checkedIn ? null : () => _submitAttendance('انصراف'),
              icon: const Icon(Icons.logout), label: const Text('تصوير وتسجيل الانصراف')),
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
