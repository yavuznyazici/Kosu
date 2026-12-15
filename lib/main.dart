import 'dart:async';
import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kosu/services/notification_service.dart';
import 'package:kosu/services/plan_service.dart';
import 'package:kosu/services/storage_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr_TR');
  await NotificationService.initialize();
  runApp(const KosuApp());
}

class KosuApp extends StatefulWidget {
  const KosuApp({super.key});
  @override
  State<KosuApp> createState() => _KosuAppState();
}

class _KosuAppState extends State<KosuApp> {
  bool dark = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Koşu',
    debugShowCheckedModeBanner: false,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff176b55)), useMaterial3: true, scaffoldBackgroundColor: const Color(0xfff5f7f6)),
    darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff65c6a5), brightness: Brightness.dark), useMaterial3: true),
    home: HomeShell(onTheme: (v) => setState(() => dark = v), dark: dark),
  );
}

class HomeShell extends StatefulWidget {
  final ValueChanged<bool> onTheme;
  final bool dark;
  const HomeShell({super.key, required this.onTheme, required this.dark});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  bool loaded = false;
  Map<String, dynamic> state = {};
  int level = 1;
  Map<String, dynamic> profile = {};
  List<Map<String, dynamic>> logs = [];
  List<Map<String, dynamic>> checks = [];
  List<Map<String, dynamic>> badges = [];
  bool reminder = true;
  int reminderHour = 19;
  int reminderMinute = 0;
  bool alarmSound = true;
  bool vibration = true;
  bool autoNormal = false;
  bool swimSaturday = true;
  String goal = '30 dakika rahat koşu';
  String? activeSession;
  Timer? ticker;
  VoidCallback? timerRefresh;
  int remaining = 0;
  int intervalIndex = 0;
  List<Map<String, int>> intervals = [];
  bool waiting = false;
  bool paused = false;
  bool alarmMode = false;
  String timerPhase = 'Koşu';
  DateTime? sessionStarted;
  int elapsedTotal = 0;
  int runSeconds = 0;
  int walkSeconds = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    state = await StorageService.load();
    profile = Map<String, dynamic>.from(state['profile'] ?? {
      'age': 34, 'gender': 'Erkek', 'height': 181.0, 'weight': 85.0,
      'targetWeight': null, 'steps': 6000, 'level': 'Yeni başlayan',
      'history': 'Düzenli spor yapmıyor', 'swim': 'Cumartesi günleri genellikle',
    });
    level = (state['level'] ?? 1) as int;
    logs = List<Map<String, dynamic>>.from((state['logs'] ?? []).map((e) => Map<String, dynamic>.from(e)));
    checks = List<Map<String, dynamic>>.from((state['checks'] ?? []).map((e) => Map<String, dynamic>.from(e)));
    badges = List<Map<String, dynamic>>.from((state['badges'] ?? []).map((e) => Map<String, dynamic>.from(e)));
    reminder = state['reminder'] ?? true;
    reminderHour = state['reminderHour'] ?? 19;
    reminderMinute = state['reminderMinute'] ?? 0;
    alarmSound = state['alarmSound'] ?? true;
    vibration = state['vibration'] ?? true;
    autoNormal = state['autoNormal'] ?? false;
    swimSaturday = state['swimSaturday'] ?? true;
    goal = state['goal'] ?? '30 dakika rahat koşu';
    if (state['activeTimer'] is Map) {
      final t = Map<String, dynamic>.from(state['activeTimer']);
      intervalIndex = t['index'] ?? 0;
      remaining = t['remaining'] ?? 0;
      waiting = t['waiting'] ?? false;
      paused = true;
      alarmMode = t['alarm'] ?? true;
      timerPhase = t['phase'] ?? 'Koşu';
      intervals = PlanService.intervalsForLevel(level);
    }
    loaded = true;
    await _persist();
    if (mounted) setState(() {});
  }

  Future<void> _persist() async {
    state = {
      'profile': profile, 'level': level, 'logs': logs, 'checks': checks, 'badges': badges,
      'reminder': reminder, 'reminderHour': reminderHour, 'reminderMinute': reminderMinute,
      'alarmSound': alarmSound, 'vibration': vibration, 'autoNormal': autoNormal,
      'swimSaturday': swimSaturday, 'goal': goal,
      'activeTimer': activeSession == null ? (remaining > 0 || waiting ? {
        'index': intervalIndex, 'remaining': remaining, 'waiting': waiting,
        'paused': paused, 'alarm': alarmMode, 'phase': timerPhase,
      } : null) : null,
    };
    await StorageService.save(state);
  }

  String _date(DateTime d) => DateFormat('dd.MM.yyyy').format(d);
  Map<String, dynamic>? _todayLog() {
    final key = _date(DateTime.now());
    for (final l in logs) { if (l['date'] == key) return l; }
    return null;
  }

  int _daysSinceLastWorkout() {
    if (logs.isEmpty) return 99;
    final dates = logs.where((e) => e['completed'] == true).map((e) {
      try { return DateFormat('dd.MM.yyyy').parse(e['date']); } catch (_) { return DateTime(2000); }
    }).toList()..sort((a,b) => b.compareTo(a));
    if (dates.isEmpty) return 99;
    return DateTime.now().difference(dates.first).inDays;
  }

  PlanDecision _decision() {
    final recent = logs.where((e) => e['completed'] == true).toList()
      ..sort((a,b) => DateFormat('dd.MM.yyyy').parse(b['date']).compareTo(DateFormat('dd.MM.yyyy').parse(a['date'])));
    final hard = recent.take(2).where((e) => e['difficulty'] == 'Zor').length;
    final latest = recent.isEmpty ? <String,dynamic>{} : recent.first;
    final check = checks.isEmpty ? <String,dynamic>{} : checks.last;
    return PlanService.decide(
      daysSinceLastWorkout: _daysSinceLastWorkout(), recentHardCount: hard,
      pain: latest['pain'] ?? 'Hayır', energy: check['energy'] ?? latest['energy'] ?? 'İyi',
      readiness: check['ready'] ?? 'Evet', currentLevel: level,
    );
  }

  PlanDay _plan(DateTime date) {
    final template = PlanService.templateFor(date);
    if (date.weekday == DateTime.saturday && swimSaturday) {
      return PlanDay(date, 'Koşu / yüzme alternatifi', 'Yüzme imkânın varsa rahat yüzme; yoksa toparlanmana göre hafif alternatif.');
    }
    if (date.year == DateTime.now().year && date.month == DateTime.now().month && date.day == DateTime.now().day) {
      final d = _decision();
      if (d.action == 'rest') return PlanDay(date, 'Dinlenme', d.reason);
      if (d.action == 'lighten') return PlanDay(date, 'Hafif hareket', d.reason);
    }
    if (template.kind == 'Koşu') {
      final ints = PlanService.intervalsForLevel(level);
      final total = ints.fold<int>(0, (a, e) => a + e['run']! + e['walk']!);
      return PlanDay(date, 'Koşu', 'Seviye $level • ${ints.length} koşu aralığı • yaklaşık ${(total/60).round()} dakika');
    }
    return template;
  }

  Future<void> _startTimer(bool alarm) async {
    if (intervals.isEmpty) intervals = PlanService.intervalsForLevel(level);
    if (intervals.isEmpty) return;
    alarmMode = alarm;
    intervalIndex = 0;
    timerPhase = 'Koşu';
    remaining = intervals.first['run']!;
    waiting = false; paused = false;
    sessionStarted = DateTime.now();
    elapsedTotal = 0; runSeconds = 0; walkSeconds = 0;
    activeSession = DateTime.now().millisecondsSinceEpoch.toString();
    await _persist();
    _runTicker();
    if (mounted) setState(() {});
    _timerDialog();
  }

  void _runTicker() {
    ticker?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (paused || waiting || remaining <= 0) return;
      setState(() {
        remaining--;
        elapsedTotal++;
        if (timerPhase == 'Koşu') { runSeconds++; } else { walkSeconds++; }
      });
      timerRefresh?.call();
      if (remaining <= 0) {
        if (alarmSound) SystemSound.play(SystemSoundType.alert);
        if (vibration) HapticFeedback.vibrate();
        if (timerPhase == 'Koşu' && (intervals[intervalIndex]['walk'] ?? 0) > 0) {
          waiting = !autoNormal || alarmMode;
          if (!waiting) _nextPhase('Yürüyüş');
        } else if (intervalIndex < intervals.length - 1) {
          waiting = !autoNormal || alarmMode;
          if (!waiting) _advanceInterval();
          else timerPhase = timerPhase == 'Koşu' ? 'Koşu' : 'Yürüyüş';
        } else {
          waiting = true;
          timerPhase = 'Bitti';
        }
        await _persist();
      }
    });
  }

  void _nextPhase(String phase) {
    timerPhase = phase;
    remaining = phase == 'Yürüyüş' ? intervals[intervalIndex]['walk']! : intervals[intervalIndex]['run']!;
    waiting = false;
    setState(() {});
    _persist();
  }

  void _advanceInterval() {
    intervalIndex++;
    if (intervalIndex >= intervals.length) {
      timerPhase = 'Bitti'; waiting = true; remaining = 0;
    } else {
      timerPhase = 'Koşu';
      remaining = intervals[intervalIndex]['run']!;
      waiting = false;
    }
    setState(() {});
    _persist();
  }

  Future<void> _confirmTransition() async {
    if (timerPhase == 'Bitti') {
      ticker?.cancel();
      activeSession = null;
      await _finishWorkout(elapsedTotal, runSeconds, walkSeconds, 'Zamanlayıcı');
      return;
    }
    waiting = false;
    if (timerPhase == 'Koşu' && (intervals[intervalIndex]['walk'] ?? 0) > 0) {
      _nextPhase('Yürüyüş');
    } else if (intervalIndex < intervals.length - 1) {
      _advanceInterval();
    } else {
      timerPhase = 'Bitti'; waiting = true; remaining = 0;
    }
    await _persist();
  }

  Future<void> _finishWorkout(int total, int run, int walk, String source) async {
    final record = <String, dynamic>{
      'date': _date(DateTime.now()), 'completed': true, 'kind': 'Koşu',
      'total': total, 'run': run, 'walk': walk, 'sets': intervals.length,
      'difficulty': 'Normal', 'pain': 'Hayır', 'energy': 'İyi', 'source': source,
      'distance': null, 'note': '',
    };
    logs.removeWhere((e) => e['date'] == record['date']);
    logs.add(record);
    final count = logs.where((e) => e['completed'] == true).length;
    if (count == 1) _award('İlk Adım', 'İlk antrenmanını tamamladın.');
    if (count >= 5) _award('İstikrar', '5 antrenman kaydı oluşturdun.');
    if (run >= 300) _award('5 Dakika', 'İlk kesintisiz 5 dakika koşu eşiği.');
    activeSession = null; waiting = false; paused = false; remaining = 0;
    await _persist();
    if (mounted) {
      Navigator.of(context, rootNavigator: true).maybePop();
      _reviewDialog(record);
    }
  }

  void _award(String name, String description) {
    if (!badges.any((b) => b['name'] == name)) badges.add({'name': name, 'description': description, 'date': _date(DateTime.now())});
  }

  void _timerDialog() {
    showDialog(context: context, barrierDismissible: false, builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        timerRefresh = () => update(() {});
        return AlertDialog(
          title: Text(alarmMode ? 'Alarmla Başla' : 'Normal Başla'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(timerPhase.toUpperCase(), style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: timerPhase == 'Koşu' ? Colors.deepOrange : Colors.teal)),
            const SizedBox(height: 10),
            Text('${(remaining ~/ 60).toString().padLeft(2,'0')}:${(remaining % 60).toString().padLeft(2,'0')}', style: const TextStyle(fontSize: 52, fontWeight: FontWeight.bold)),
            Text('Set ${intervalIndex + 1} / ${intervals.length}'),
            if (waiting) Padding(padding: const EdgeInsets.only(top: 14), child: Text(timerPhase == 'Bitti' ? 'Antrenman tamamlandı.' : 'Aşama tamamlandı. Sonraki aşamaya geçmek için OK’ye bas.', textAlign: TextAlign.center)),
          ]),
          actions: [
            TextButton(onPressed: () { setState(() => paused = !paused); if (!paused) _runTicker(); update(() {}); _persist(); }, child: Text(paused ? 'Devam et' : 'Duraklat')),
            TextButton(onPressed: () async {
              final ok = await showDialog<bool>(context: ctx, builder: (c) => AlertDialog(title: const Text('Antrenmanı bitir?'), content: const Text('Mevcut antrenman tamamlanmadan kaydedilecek.'), actions: [TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('Vazgeç')), TextButton(onPressed: () => Navigator.pop(c,true), child: const Text('Bitir'))]));
              if (ok == true) { ticker?.cancel(); activeSession = null; Navigator.pop(ctx); await _finishWorkout(elapsedTotal,runSeconds,walkSeconds,'Manuel bitir'); }
            }, child: const Text('Bitir')),
            if (waiting) FilledButton(onPressed: () async { await _confirmTransition(); update(() {}); }, child: const Text('OK / Devam Et')),
          ],
        );
      },
    )).then((_) { timerRefresh = null; if (timerPhase != 'Bitti') ticker?.cancel(); });
  }

  void _reviewDialog(Map<String, dynamic> record) {
    String difficulty = 'Normal', pain = 'Hayır', energy = 'İyi', note = '';
    showDialog(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: const Text('Antrenman değerlendirmesi'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _choice('Antrenman nasıldı?', ['Kolay','Normal','Zor'], difficulty, (v) => update(() => difficulty=v)),
        _choice('Ağrı / rahatsızlık', ['Hayır','Hafif','Belirgin'], pain, (v) => update(() => pain=v)),
        _choice('Enerji', ['İyi','Orta','Düşük'], energy, (v) => update(() => energy=v)),
        TextField(decoration: const InputDecoration(labelText: 'İsteğe bağlı not'), onChanged: (v) => note=v),
      ])),
      actions: [FilledButton(onPressed: () async {
        record['difficulty']=difficulty; record['pain']=pain; record['energy']=energy; record['note']=note;
        final d = _decision();
        if (d.action == 'controlled_progress') level = d.level;
        await _persist();
        if (ctx.mounted) Navigator.pop(ctx);
        if (mounted) setState(() {});
      }, child: const Text('Kaydet'))],
    )));
  }

  Widget _choice(String title, List<String> options, String value, ValueChanged<String> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      Wrap(spacing: 6, children: options.map((v) => ChoiceChip(label: Text(v), selected: value == v, onSelected: (_) => onChanged(v))).toList()),
    ]),
  );

  Future<void> _manualComplete() async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Antrenmanı tamamladın mı?'),
      content: const Text('Zamanlayıcı kullanılmadan tamamlandı olarak kaydedilecek.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Vazgeç')), FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Evet, tamamladım'))],
    ));
    if (confirm != true) return;
    final r = {'date':_date(DateTime.now()),'completed':true,'kind':'Koşu','total':0,'run':0,'walk':0,'sets':0,'difficulty':'Normal','pain':'Hayır','energy':'İyi','source':'Manuel','distance':null,'note':''};
    logs.removeWhere((e)=>e['date']==r['date']); logs.add(r);
    await _persist(); _reviewDialog(r); setState(() {});
  }

  Future<void> _deferDay() async {
    final choice = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(title: const Text('Bugünü ertele'), leading: const Icon(Icons.schedule), onTap: ()=>Navigator.pop(ctx,'Ertelendi')),
      ListTile(title: const Text('Bugünü pas geç'), leading: const Icon(Icons.skip_next), onTap: ()=>Navigator.pop(ctx,'Pas geç')),
      ListTile(title: const Text('Vazgeç'), onTap: ()=>Navigator.pop(ctx,null)),
    ])));
    if (choice == null) return;
    logs.removeWhere((e)=>e['date']==_date(DateTime.now()));
    logs.add({'date':_date(DateTime.now()),'completed':false,'kind':choice,'total':0,'run':0,'walk':0,'note':''});
    await _persist(); setState(() {});
  }

  Future<void> _dailyCheck() async {
    String sleep='İyi', energy='İyi', fatigue='Yok', pain='Yok', ready='Evet';
    await showDialog(context: context, builder: (ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(
      title: const Text('Bugün kendimi nasıl hissediyorum?'),
      content: SingleChildScrollView(child: Column(mainAxisSize:MainAxisSize.min,children:[
        _choice('Uyku',['İyi','Orta','Kötü'],sleep,(v)=>update(()=>sleep=v)),
        _choice('Enerji',['İyi','Orta','Düşük'],energy,(v)=>update(()=>energy=v)),
        _choice('Kas yorgunluğu',['Yok','Hafif','Belirgin'],fatigue,(v)=>update(()=>fatigue=v)),
        _choice('Ağrı / rahatsızlık',['Yok','Var'],pain,(v)=>update(()=>pain=v)),
        _choice('Koşmaya hazır mısın?',['Evet','Emin değilim','Hayır'],ready,(v)=>update(()=>ready=v)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Kontrolü geç')),FilledButton(onPressed:()async{
        checks.add({'date':_date(DateTime.now()),'sleep':sleep,'energy':energy,'fatigue':fatigue,'pain':pain,'ready':ready});
        await _persist(); if(ctx.mounted)Navigator.pop(ctx); if(mounted)setState((){});
      },child:const Text('Kaydet'))],
    )));
  }

  Widget _home() {
    if (!loaded) return const Center(child:CircularProgressIndicator());
    final today = DateTime.now();
    final plan = _plan(today);
    final log = _todayLog();
    final dayNumber = today.isBefore(DateTime(2026,12,15)) ? 0 : today.difference(DateTime(2026,12,15)).inDays + 1;
    final progress = (dayNumber.clamp(0,90))/90;
    final decision = _decision();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(DateFormat('EEEE, d MMMM yyyy','tr_TR').format(today), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Bugünkü plan',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),Chip(label:Text(log?['completed']==true?'Tamamlandı':plan.kind))]),
        const SizedBox(height:8),
        Text(plan.kind,style:const TextStyle(fontSize:27,fontWeight:FontWeight.bold)),
        Text(plan.description),
        const SizedBox(height:16),
        if(plan.kind.contains('Koşu')) Text('Seviye $level • ${PlanService.intervalsForLevel(level).length} koşu aralığı'),
        const SizedBox(height:8),
        LinearProgressIndicator(value:progress),
        const SizedBox(height:6),
        Text(dayNumber<=90?'90 günlük başlangıç yolculuğu • Gün ${dayNumber.clamp(0,90)} / 90':'90 günlük başlangıç dönemi tamamlandı • Dinamik program devam ediyor'),
      ]))),
      Card(child: Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Yarın için önerim',style:TextStyle(fontWeight:FontWeight.bold)),
        Text(_plan(today.add(const Duration(days:1))).kind),
        Text(_plan(today.add(const Duration(days:1))).description),
      ]))),
      if (decision.reason.isNotEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text('Planlama notu: ${decision.reason}',style:TextStyle(color:Theme.of(context).colorScheme.secondary))),
      const SizedBox(height:8),
      Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:()=>_startTimer(false),icon:const Icon(Icons.play_arrow),label:const Text('Normal Başla'))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.icon(onPressed:()=>_startTimer(true),icon:const Icon(Icons.alarm),label:const Text('Alarmla Başla'))),
      ]),
      const SizedBox(height:8),
      FilledButton.tonalIcon(onPressed:_manualComplete,icon:const Icon(Icons.check_circle),label:const Text('Antrenmanı tamamladım')),
      OutlinedButton.icon(onPressed:_deferDay,icon:const Icon(Icons.event_busy),label:const Text('Bugünü ertele / pas geç')),
      OutlinedButton.icon(onPressed:_dailyCheck,icon:const Icon(Icons.health_and_safety),label:const Text('Bugün kendimi nasıl hissediyorum?')),
      Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Antrenman öncesi kısa kontrol',style:TextStyle(fontWeight:FontWeight.bold)),
        const Text('Uygun ayakkabı • Güvenli ve aydınlık rota • Hava koşullarına uygun kıyafet • Isınma • Susuz kalmama'),
        const SizedBox(height:6),Text('Antrenman sonunda 3–5 dakika yavaş yürü ve rahatla.',style:TextStyle(color:Theme.of(context).colorScheme.secondary)),
      ]))),
      if (badges.isNotEmpty) Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Koşu yolculuğu rozetleri',style:TextStyle(fontWeight:FontWeight.bold)),
        Wrap(spacing:6,children:badges.map((b)=>Chip(avatar:const Icon(Icons.workspace_premium),label:Text(b['name']))).toList()),
      ]))),
    ]);
  }

  Widget _calendar() {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final days = DateTime(now.year,now.month+1,0).day;
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text(DateFormat('MMMM yyyy','tr_TR').format(now),style:Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height:12),
      GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:7,children:[
        for(final d in ['Pzt','Sal','Çar','Per','Cum','Cmt','Paz']) Center(child:Text(d,style:const TextStyle(fontWeight:FontWeight.bold))),
        for(var i=0;i<first.weekday-1;i++) const SizedBox(),
        for(var day=1;day<=days;day++) _calendarDay(DateTime(now.year,now.month,day)),
      ]),
      const SizedBox(height:12),
      const Text('Yeşil: tamamlandı • Gri: dinlenme • Turuncu: ertelendi/pas geç'),
      const SizedBox(height:16),
      const Text('Son kayıtlar',style:TextStyle(fontWeight:FontWeight.bold)),
      ...logs.reversed.take(20).map((l)=>ListTile(leading:Icon(l['completed']==true?Icons.check_circle:Icons.event_note),title:Text('${l['date']} • ${l['kind']??'Koşu'}'),subtitle:Text(l['note']??''),trailing:Text(l['completed']==true?'Tamamlandı':'Plan'))),
    ]);
  }

  Widget _calendarDay(DateTime date) {
    final key=_date(date);
    final log=logs.where((e)=>e['date']==key).firstOrNull;
    Color? color;
    if(log?['completed']==true) color=Colors.green;
    else if(log!=null) color=Colors.orange;
    else if(PlanService.templateFor(date).kind=='Dinlenme') color=Colors.grey.shade300;
    return InkWell(onTap:()=>_dayDetail(date,log),child:Container(margin:const EdgeInsets.all(2),decoration:BoxDecoration(color:color?.withOpacity(.35),borderRadius:BorderRadius.circular(8),border:Border.all(color:color??Colors.transparent)),child:Center(child:Text('${date.day}'))));
  }

  void _dayDetail(DateTime date, Map<String,dynamic>? log) {
    showModalBottomSheet(context:context,builder:(ctx)=>SafeArea(child:Padding(padding:const EdgeInsets.all(18),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(_date(date),style:Theme.of(context).textTheme.titleLarge),
      Text(log==null?_plan(date).description:'${log['kind']} • ${log['completed']==true?'Tamamlandı':'Tamamlanmadı'}'),
      if(log!=null) Text('Koşu ${((log['run']??0)/60).round()} dk • Yürüyüş ${((log['walk']??0)/60).round()} dk • ${log['difficulty']??''}'),
      if(log!=null) Text(log['note']??''),
      TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Kapat')),
    ]))));
  }

  Widget _stats() {
    final completed=logs.where((e)=>e['completed']==true).toList();
    final run=completed.fold<int>(0,(a,e)=>a+(e['run'] as int? ?? 0));
    final walk=completed.fold<int>(0,(a,e)=>a+(e['walk'] as int? ?? 0));
    final active=completed.fold<int>(0,(a,e)=>a+(e['total'] as int? ?? 0));
    final distances=completed.where((e)=>e['distance'] is num).fold<double>(0,(a,e)=>a+(e['distance'] as num).toDouble());
    final weights=state['weights'] is List ? List<Map<String,dynamic>>.from((state['weights'] as List).map((e)=>Map<String,dynamic>.from(e))) : <Map<String,dynamic>>[];
    return ListView(padding:const EdgeInsets.all(16),children:[
      Text('İstatistikler',style:Theme.of(context).textTheme.headlineSmall),
      Wrap(spacing:8,runSpacing:8,children:[
        _metric('Koşu antrenmanı','${completed.length}'),
        _metric('Koşu süresi','${(run/60).round()} dk'),
        _metric('Yürüyüş süresi','${(walk/60).round()} dk'),
        _metric('Toplam aktif süre','${(active/60).round()} dk'),
        _metric('Ortalama süre',completed.isEmpty?'—':'${(active/60/completed.length).round()} dk'),
        _metric('Son 7 gün', '${completed.where((e){try{return DateFormat('dd.MM.yyyy').parse(e['date']).isAfter(DateTime.now().subtract(const Duration(days:7)));}catch(_){return false;}}).length}'),
        _metric('Mesafe',distances==0?'Veri yok':'${distances.toStringAsFixed(2)} km'),
        _metric('Rozet','${badges.length}'),
      ]),
      const SizedBox(height:20),
      _chartCard('1. Antrenman tamamlama',completed.length,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:logs.length.toDouble(),color:Colors.grey,width:18)]),BarChartGroupData(x:1,barRods:[BarChartRodData(toY:completed.length.toDouble(),color:Colors.green,width:18)])],['Plan','Tamam']),
      _chartCard('2. Haftalık koşu süresi (dk)',run,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:run/60,color:Colors.teal)])],['Toplam']),
      _chartCard('3. Koşu / yürüyüş dağılımı',active,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:run/60,color:Colors.deepOrange),BarChartRodData(toY:walk/60,color:Colors.blue)])],['Dakika']),
      _chartCard('4. Mesafe ve tempo',distances,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:distances,color:Colors.purple)])],['Manuel km']),
      _chartCard('5. Antrenman süreleri',active,[for(var i=0;i<completed.length;i++) BarChartGroupData(x:i,barRods:[BarChartRodData(toY:((completed[i]['total']??0) as int)/60,color:Colors.indigo)])],completed.map((e)=>e['date'].toString().substring(0,5)).toList()),
      _chartCard('6. Aktivite türü dağılımı',logs.length,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:completed.length.toDouble(),color:Colors.green),BarChartRodData(toY:logs.where((e)=>e['kind']=='Ertelendi').length.toDouble(),color:Colors.orange)])],['Kayıt']),
      _chartCard('7. Devamlılık görünümü',logs.length,[for(var i=0;i<logs.length;i++) BarChartGroupData(x:i,barRods:[BarChartRodData(toY:logs[i]['completed']==true?1:0.3,color:logs[i]['completed']==true?Colors.green:Colors.grey)])],logs.map((e)=>e['date'].toString().substring(0,5)).toList()),
      _chartCard('8. Zorluk ve enerji',completed.length,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:completed.where((e)=>e['difficulty']=='Kolay').length.toDouble(),color:Colors.green),BarChartRodData(toY:completed.where((e)=>e['difficulty']=='Normal').length.toDouble(),color:Colors.blue),BarChartRodData(toY:completed.where((e)=>e['difficulty']=='Zor').length.toDouble(),color:Colors.orange)])],['Yanıt']),
      _chartCard('9. Ağrı / rahatsızlık günlüğü',completed.length,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:completed.where((e)=>e['pain']=='Hafif').length.toDouble(),color:Colors.orange),BarChartRodData(toY:completed.where((e)=>e['pain']=='Belirgin').length.toDouble(),color:Colors.red)])],['Beyan']),
      _chartCard('10. Kilo değişimi',weights.length,[for(var i=0;i<weights.length;i++) BarChartGroupData(x:i,barRods:[BarChartRodData(toY:(weights[i]['kg'] as num).toDouble(),color:Colors.pink)])],weights.map((e)=>e['date'].toString()).toList()),
      _chartCard('11. Set başarısı',completed.fold<int>(0,(a,e)=>a+(e['sets'] as int? ?? 0)),[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:completed.fold<int>(0,(a,e)=>a+(e['sets'] as int? ?? 0)).toDouble(),color:Colors.cyan)])],['Set']),
      _chartCard('12. Kişisel rekorlar',run,[BarChartGroupData(x:0,barRods:[BarChartRodData(toY:completed.fold<int>(0,(a,e)=>a+(e['run'] as int? ?? 0)).toDouble()/60,color:Colors.amber)])],['Koşu dk']),
      const Text('Grafikler yalnızca kaydedilmiş verilerden hesaplanır. Mesafe ve kilo verisi girilmediyse tahmin üretilmez.'),
    ]);
  }

  Widget _metric(String title,String value)=>SizedBox(width:MediaQuery.of(context).size.width/2-24,child:Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:TextStyle(color:Theme.of(context).colorScheme.secondary)),Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold))]))));

  Widget _chartCard(String title,num total,List<BarChartGroupData> bars,List<String> labels) => Card(
    child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),
      const SizedBox(height:12),
      if(total==0 || bars.isEmpty) const Padding(padding:EdgeInsets.all(20),child:Text('Henüz yeterli kayıt yok. Antrenman verileri eklendikçe grafik oluşacak.'))
      else SizedBox(height:150,child:BarChart(BarChartData(barGroups:bars,gridData:const FlGridData(show:true),borderData:FlBorderData(show:false),titlesData:FlTitlesData(bottomTitles:AxisTitles(sideTitles:SideTitles(showTitles:true,getTitlesWidget:(v,m)=>Padding(padding:const EdgeInsets.only(top:6),child:Text(v.toInt()>=0&&v.toInt()<labels.length?labels[v.toInt()]:'',style:const TextStyle(fontSize:9))))),leftTitles:const AxisTitles(sideTitles:SideTitles(showTitles:true,reservedSize:28)),topTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),rightTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false))))),
    ])));

  Widget _settings() => ListView(padding:const EdgeInsets.all(16),children:[
    Text('Profil ve ayarlar',style:Theme.of(context).textTheme.headlineSmall),
    Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
      _numberField('Yaş','age',34,integer:true),
      _numberField('Boy (cm)','height',181),
      _numberField('Güncel kilo (kg)','weight',85),
      _numberField('Hedef kilo (kg) – isteğe bağlı','targetWeight',0),
      _numberField('Günlük ortalama adım','steps',6000,integer:true),
      DropdownButtonFormField<String>(value:profile['gender'],decoration:const InputDecoration(labelText:'Cinsiyet (isteğe bağlı)'),items:['Erkek','Kadın','Belirtmek istemiyorum'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v){profile['gender']=v;_persist();setState((){});}),
      DropdownButtonFormField<String>(value:goal,decoration:const InputDecoration(labelText:'Ana hedef'),items:['30 dakika rahat koşu','Genel sağlık / alışkanlık','5 km rahat tamamlamak','Süreklilik','Yüzme ve genel kondisyon'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(),onChanged:(v){if(v!=null){goal=v;_persist();setState((){});}}),
      const SizedBox(height:8),
      Text('BMI: ${((profile['weight'] as num)/( ((profile['height'] as num)/100)*((profile['height'] as num)/100))).toStringAsFixed(1)} • Yalnızca genel bilgilendirme; antrenman yoğunluğunu belirlemez.'),
      const SizedBox(height:8),
      OutlinedButton.icon(onPressed:_addWeight,icon:const Icon(Icons.monitor_weight),label:const Text('Kilo ölçümü ekle')),
      OutlinedButton.icon(onPressed:_addDistance,icon:const Icon(Icons.route),label:const Text('Mesafe kaydı ekle')),
    ]))),
    SwitchListTile(title:const Text('Günlük hatırlatma'),value:reminder,onChanged:(v)async{reminder=v;if(v){await NotificationService.scheduleDaily(reminderHour, reminderMinute, 'Bugünün planına göz at. Dinlenme de programın bir parçasıdır.');}else{await NotificationService.cancelDaily();}await _persist();setState((){});}),
    ListTile(title:Text('Hatırlatma saati: ${reminderHour.toString().padLeft(2,'0')}:${reminderMinute.toString().padLeft(2,'0')}'),trailing:const Icon(Icons.access_time),onTap:()async{final t=await showTimePicker(context:context,initialTime:TimeOfDay(hour:reminderHour,minute:reminderMinute));if(t!=null){reminderHour=t.hour;reminderMinute=t.minute;if(reminder)await NotificationService.scheduleDaily(reminderHour, reminderMinute,'Yarın için planını kontrol et.');await _persist();setState((){});}}),
    SwitchListTile(title:const Text('Alarm sesi'),value:alarmSound,onChanged:(v){alarmSound=v;_persist();setState((){});}),
    SwitchListTile(title:const Text('Titreşim'),value:vibration,onChanged:(v){vibration=v;_persist();setState((){});}),
    SwitchListTile(title:const Text('Normal modda otomatik interval geçişi'),subtitle:const Text('Alarm modunda OK onayı daima zorunludur.'),value:autoNormal,onChanged:(v){autoNormal=v;_persist();setState((){});}),
    SwitchListTile(title:const Text('Cumartesi yüzme imkânı varsayımı'),value:swimSaturday,onChanged:(v){swimSaturday=v;_persist();setState((){});}),
    SwitchListTile(title:const Text('Koyu tema'),value:widget.dark,onChanged:widget.onTheme),
    ListTile(leading:const Icon(Icons.backup),title:const Text('Verileri JSON olarak dışa aktar'),onTap:_exportData),
    ListTile(leading:const Icon(Icons.delete_forever,color:Colors.red),title:const Text('Tüm verileri sil'),onTap:_deleteAll),
    const Padding(padding:EdgeInsets.all(12),child:Text('Sağlık uyarısı: Bilinen sağlık sorunu, sakatlık, göğüs ağrısı, bayılma/baş dönmesi veya egzersiz kısıtlaması varsa başlamadan önce sağlık profesyoneline danış. Şiddetli veya devam eden ağrıda egzersizi bırak. Göğüs ağrısı, bayılma veya ciddi nefes darlığında acil tıbbi yardım al.')),
  ]);

  Widget _numberField(String label,String key,num fallback,{bool integer=false})=>TextFormField(
    initialValue:(profile[key]??fallback).toString(),
    keyboardType:const TextInputType.numberWithOptions(decimal:true),
    decoration:InputDecoration(labelText:label),
    onChanged:(v){final n=num.tryParse(v);if(n!=null){profile[key]=integer?n.toInt():n;_persist();setState((){});}},
  );

  Future<void> _addWeight() async {
    final c=TextEditingController(text:(profile['weight']??85).toString());
    final v=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Kilo kaydı'),content:TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(suffixText:'kg')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,double.tryParse(c.text.replaceAll(',','.'))),child:const Text('Kaydet'))]));
    if(v!=null){profile['weight']=v;final w=List<Map<String,dynamic>>.from((state['weights']??[]).map((e)=>Map<String,dynamic>.from(e)));w.add({'date':_date(DateTime.now()),'kg':v});state['weights']=w;await _persist();setState((){});}
  }

  Future<void> _addDistance() async {
    final c=TextEditingController();
    final v=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Manuel mesafe kaydı'),content:TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Mesafe',suffixText:'km')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,double.tryParse(c.text.replaceAll(',','.'))),child:const Text('Kaydet'))]));
    if(v!=null && logs.isNotEmpty){logs.last['distance']=v;await _persist();setState((){});}
  }

  Future<void> _exportData() async {
    final data=jsonEncode({...state,'profile':profile,'logs':logs,'checks':checks,'badges':badges});
    await Clipboard.setData(ClipboardData(text:data));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('JSON yedek panoya kopyalandı. Güvenli bir yere kaydedebilirsin.')));
  }

  Future<void> _deleteAll() async {
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Tüm veriler silinsin mi?'),content:const Text('Profil, antrenman geçmişi, ölçümler ve rozetler silinir. Bu işlem geri alınamaz.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Vazgeç')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Tümünü sil'))]));
    if(yes==true){await StorageService.clear();logs=[];checks=[];badges=[];level=1;profile={'age':34,'gender':'Erkek','height':181.0,'weight':85.0,'targetWeight':null,'steps':6000,'level':'Yeni başlayan','history':'Düzenli spor yapmıyor'};await _persist();setState((){});}
  }

  @override
  Widget build(BuildContext context) {
    final pages=[_home(),_calendar(),_stats(),_settings()];
    return Scaffold(
      appBar:AppBar(title:const Text('Koşu',style:TextStyle(fontWeight:FontWeight.bold)),centerTitle:false,actions:[IconButton(onPressed:()=>_dailyCheck(),icon:const Icon(Icons.favorite_outline),tooltip:'Günlük hazırlık')]),
      body:pages[tab],
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[
        NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Ana Sayfa'),
        NavigationDestination(icon:Icon(Icons.calendar_month_outlined),selectedIcon:Icon(Icons.calendar_month),label:'Takvim'),
        NavigationDestination(icon:Icon(Icons.insights_outlined),selectedIcon:Icon(Icons.insights),label:'İstatistik'),
        NavigationDestination(icon:Icon(Icons.settings_outlined),selectedIcon:Icon(Icons.settings),label:'Ayarlar'),
      ]),
    );
  }
}
