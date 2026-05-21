import 'package:flutter/material.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
 
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CoopComMVPApp());
}
 
class CoopComMVPApp extends StatelessWidget {
  const CoopComMVPApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CoopComm',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: const MainScreen(),
    );
  }
}
 
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}
 
class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [const BadgerPage(), const HistoriquePage()];
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE8ECF1), height: 1),
        ),
        title: RichText(
          text: const TextSpan(
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -1.5),
            children: [
              TextSpan(text: 'Co', style: TextStyle(color: Color(0xFF4DC3E8))),
              TextSpan(text: 'op', style: TextStyle(color: Color(0xFF6B3FA0))),
              TextSpan(text: 'Comm', style: TextStyle(color: Color(0xFF4DC3E8))),
              TextSpan(text: '.', style: TextStyle(color: Color(0xFF6B3FA0))),
            ],
          ),
        ),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.nfc_outlined), selectedIcon: Icon(Icons.nfc), label: 'Badger'),
          NavigationDestination(icon: Icon(Icons.history_outlined), selectedIcon: Icon(Icons.history), label: 'Interventions'),
        ],
      ),
    );
  }
}
 
class BadgerPage extends StatefulWidget {
  const BadgerPage({super.key});
  @override
  State<BadgerPage> createState() => _BadgerPageState();
}
 
class _BadgerPageState extends State<BadgerPage> {
  bool _enMission = false;
  DateTime? _heureDebut;
  bool _isScanning = false;
  bool _nfcAvailable = false;
  Timer? _timer;
  int _minutesEcoulees = 0;
  int _currentMissionNumber = 0;
 
  @override
  void initState() {
    super.initState();
    _checkNfc();
    _loadState();
  }
 
  @override
  void dispose() {
    _timer?.cancel();
    if (_isScanning) NfcManager.instance.stopSession();
    super.dispose();
  }
 
  Future<void> _checkNfc() async {
    try {
      final avail = await NfcManager.instance.checkAvailability();
      setState(() => _nfcAvailable = avail == NfcAvailability.enabled);
    } catch (_) {
      setState(() => _nfcAvailable = false);
    }
  }
 
  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final isMissionActive = prefs.getBool('is_mission_active') ?? false;
    final startStr = prefs.getString('mission_start_time');
    final savedNum = prefs.getInt('current_mission_number') ?? 0;
    setState(() {
      _enMission = isMissionActive;
      _currentMissionNumber = savedNum;
      if (isMissionActive && startStr != null) {
        _heureDebut = DateTime.parse(startStr);
        _startTimer();
      }
    });
  }
 
  void _startTimer() {
    _updateChrono();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _updateChrono());
  }
 
  void _updateChrono() {
    if (_heureDebut != null) {
      setState(() => _minutesEcoulees = DateTime.now().difference(_heureDebut!).inMinutes);
    }
  }
 
  String _formatDuree(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}min';
    return '$m min';
  }
 
  Future<int> _getNextMissionNumber() async {
    final prefs = await SharedPreferences.getInstance();
    final histStr = prefs.getString('historique') ?? '[]';
    final List<dynamic> hist = jsonDecode(histStr);
    final count = hist.where((e) => e['type'] == "Début d'intervention").length;
    return count + 1;
  }
 
  Future<void> _saveMissionStart() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final missionNum = await _getNextMissionNumber();
    await prefs.setBool('is_mission_active', true);
    await prefs.setString('mission_start_time', now.toIso8601String());
    await prefs.setInt('current_mission_number', missionNum);
    await _ajouterHistorique("Début d'intervention", now, missionNumber: missionNum);
    setState(() {
      _enMission = true;
      _heureDebut = now;
      _minutesEcoulees = 0;
      _currentMissionNumber = missionNum;
    });
    _startTimer();
  }
 
  Future<void> _saveMissionEnd() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_mission_active', false);
    await prefs.remove('mission_start_time');
    _timer?.cancel();
    final now = DateTime.now();
    await _ajouterHistorique("Fin d'intervention", now,
        duree: _minutesEcoulees, missionNumber: _currentMissionNumber);
    setState(() {
      _enMission = false;
      _heureDebut = null;
      _minutesEcoulees = 0;
    });
  }
 
  Future<void> _ajouterHistorique(String type, DateTime time,
      {int? duree, int? missionNumber}) async {
    final prefs = await SharedPreferences.getInstance();
    final histStr = prefs.getString('historique') ?? '[]';
    List<dynamic> hist = jsonDecode(histStr);
    hist.insert(0, {
      'type': type,
      'heure': time.toIso8601String(),
      if (duree != null) 'duree': duree,
      if (missionNumber != null) 'missionNumber': missionNumber,
    });
    await prefs.setString('historique', jsonEncode(hist));
  }
 
  void _demarrerScan() {
    if (!_nfcAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('NFC non disponible.')));
      return;
    }
    setState(() => _isScanning = true);
    NfcManager.instance.startSession(
      pollingOptions: {NfcPollingOption.iso14443},
      onDiscovered: (NfcTag tag) async {
        await NfcManager.instance.stopSession();
        if (!mounted) return;
        setState(() => _isScanning = false);
        _saveMissionStart();
      },
    );
  }
 
  void _annulerScan() {
    NfcManager.instance.stopSession();
    setState(() => _isScanning = false);
  }
 
  @override
  Widget build(BuildContext context) {
    if (_isScanning) return _buildScanningScreen();
    if (_enMission) return _buildEnMissionScreen();
    return _buildAttenteScreen();
  }
 
  Widget _buildAttenteScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Prêt à badger',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E2A3A)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Appuyer sur le bouton pour commencer',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Color(0xFF9E9E9E)),
          ),
          const SizedBox(height: 48),
          GestureDetector(
            onTap: _demarrerScan,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF9E9E9E),
                boxShadow: [
                  BoxShadow(
                      color: const Color(0xFF9E9E9E).withValues(alpha: 0.35),
                      blurRadius: 28,
                      spreadRadius: 6,
                      offset: const Offset(0, 8)),
                ],
              ),
              child: Center(
                child: Image.asset(
                  'assets/images/nfc_icon.png',
                  width: 190,
                  height: 190,
                  color: Colors.black,
                  colorBlendMode: BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanningScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
      const Text(
      'Approchez votre smartphone de la badgeuse',
      textAlign: TextAlign.center,
      style: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: Color(0xFF1E2A3A)),
),
          const SizedBox(height: 24),
          Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1E2A3A).withValues(alpha: 0.08),
            ),
            child: const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 3, color: Color(0xFF1E2A3A)),
            ),
          ),
          const SizedBox(height: 24),
          TextButton(
              onPressed: _annulerScan,
              child: const Text('Annuler',
                  style: TextStyle(color: Color(0xFF6B7A8D)))),
        ],
      ),
    );
  }
 


  Widget _buildEnMissionScreen() {
    final heureStr = _heureDebut != null
        ? '${_heureDebut!.hour.toString().padLeft(2, '0')}:${_heureDebut!.minute.toString().padLeft(2, '0')}'
        : '--:--';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: const Color(0xFF2E7D32).withValues(alpha: 0.3),
                  width: 1.5),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 4))
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.circle, size: 8, color: Color(0xFF2E7D32)),
                    const SizedBox(width: 6),
                    Text('En intervention  #$_currentMissionNumber',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF2E7D32))),
                  ]),
                ),
                const SizedBox(height: 24),
                Text(_formatDuree(_minutesEcoulees),
                    style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1E2A3A),
                        letterSpacing: -2)),
                const SizedBox(height: 4),
                Text('Depuis $heureStr',
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF6B7A8D))),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _saveMissionEnd,
                    icon: const Icon(Icons.stop_rounded, size: 22),
                    label: const Text("Fin d'intervention",
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFD32F2F),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12))),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
 
class HistoriquePage extends StatefulWidget {
  const HistoriquePage({super.key});
  @override
  State<HistoriquePage> createState() => _HistoriquePageState();
}
 
class _HistoriquePageState extends State<HistoriquePage> {
  List<dynamic> _historique = [];
 
  @override
  void initState() {
    super.initState();
    _loadHistorique();
  }
 
  Future<void> _loadHistorique() async {
    final prefs = await SharedPreferences.getInstance();
    final histStr = prefs.getString('historique') ?? '[]';
    setState(() => _historique = jsonDecode(histStr));
  }
 
  String _fmtTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  String _fmtDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
 
  @override
  Widget build(BuildContext context) {
    if (_historique.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.history_outlined, size: 56, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text('Aucune intervention',
              style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500)),
        ]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _historique.length,
      itemBuilder: (context, index) {
        final item = _historique[index];
        final dt = DateTime.parse(item['heure']);
        final isDebut = item['type'] == "Début d'intervention";
        final missionNum = item['missionNumber'] as int?;
 
        final label = missionNum != null
            ? '${item['type']}  #$missionNum'
            : item['type'] as String;
 
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2))
            ],
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isDebut
                    ? const Color(0xFFE8F5E9)
                    : const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                  isDebut ? Icons.play_arrow_rounded : Icons.stop_rounded,
                  color: isDebut
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFD32F2F),
                  size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Color(0xFF1E2A3A))),
                    const SizedBox(height: 2),
                    Text('${_fmtDate(dt)} à ${_fmtTime(dt)}',
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF6B7A8D))),
                  ]),
            ),
            if (item.containsKey('duree'))
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(8)),
                child: Text('${item['duree']} min',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7A8D))),
              ),
          ]),
        );
      },
    );
  }
}
 
