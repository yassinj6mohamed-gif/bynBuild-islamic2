import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:adhan/adhan.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const kGreen = Color(0xFF0B6E4F);

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'واسلاماه',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kGreen),
      ),
      builder: (c, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Shell(),
    );
  }
}

// ---------- أدوات مساعدة ----------

String arNum(num n) {
  const d = '٠١٢٣٤٥٦٧٨٩';
  return n.toString().split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : d[i];
  }).join();
}

String fmtTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${arNum(h)}:${arNum(m)} ${d.hour < 12 ? 'ص' : 'م'}';
}

Future<Position> getPos() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw 'فعّل خدمة الموقع (GPS) ثم أعد المحاولة';
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) {
    p = await Geolocator.requestPermission();
  }
  if (p == LocationPermission.denied ||
      p == LocationPermission.deniedForever) {
    throw 'صلاحية الموقع مرفوضة، فعّلها من إعدادات التطبيق';
  }
  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)),
  );
}

Future<Coordinates> getCoords() async {
  final sp = await SharedPreferences.getInstance();
  try {
    final p = await getPos();
    await sp.setDouble('lat', p.latitude);
    await sp.setDouble('lng', p.longitude);
    return Coordinates(p.latitude, p.longitude);
  } catch (e) {
    final la = sp.getDouble('lat'), ln = sp.getDouble('lng');
    if (la != null && ln != null) return Coordinates(la, ln);
    if (e is TimeoutException) throw 'تعذّر تحديد موقعك، حاول مرة أخرى';
    rethrow;
  }
}

Future<dynamic> getJson(String url) async {
  final sp = await SharedPreferences.getInstance();
  try {
    final r =
        await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw 'status';
    final j = jsonDecode(utf8.decode(r.bodyBytes))['data'];
    await sp.setString(url, jsonEncode(j));
    return j;
  } catch (_) {
    final s = sp.getString(url);
    if (s != null) return jsonDecode(s);
    throw 'تعذّر التحميل. تأكد من اتصالك بالإنترنت ثم أعد المحاولة';
  }
}

class LoadView extends StatefulWidget {
  final Future<dynamic> Function() load;
  final Widget Function(BuildContext, dynamic) builder;
  const LoadView({super.key, required this.load, required this.builder});
  @override
  State<LoadView> createState() => _LoadViewState();
}

class _LoadViewState extends State<LoadView> {
  late Future<dynamic> f = widget.load();
  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(s.error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => setState(() => f = widget.load()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          );
        }
        return widget.builder(c, s.data);
      },
    );
  }
}

// ---------- الهيكل الرئيسي ----------

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  static const titles = ['مواقيت الصلاة', 'القرآن الكريم', 'الأذكار', 'السبحة', 'القبلة'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[i]),
        centerTitle: true,
        backgroundColor: kGreen,
        foregroundColor: Colors.white,
      ),
      body: IndexedStack(index: i, children: const [
        PrayerPage(),
        QuranPage(),
        AzkarPage(),
        TasbihPage(),
        QiblaPage(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => setState(() => i = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.access_time), label: 'المواقيت'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'القرآن'),
          NavigationDestination(icon: Icon(Icons.auto_awesome), label: 'الأذكار'),
          NavigationDestination(icon: Icon(Icons.touch_app), label: 'السبحة'),
          NavigationDestination(icon: Icon(Icons.explore), label: 'القبلة'),
        ],
      ),
    );
  }
}

// ---------- مواقيت الصلاة ----------

class PrayerPage extends StatelessWidget {
  const PrayerPage({super.key});
  @override
  Widget build(BuildContext context) => LoadView(
        load: getCoords,
        builder: (c, d) => PrayerBody(coords: d as Coordinates),
      );
}

class PrayerBody extends StatefulWidget {
  final Coordinates coords;
  const PrayerBody({super.key, required this.coords});
  @override
  State<PrayerBody> createState() => _PrayerBodyState();
}

class _PrayerBodyState extends State<PrayerBody> {
  static const methods = {
    'muslim_world_league': 'رابطة العالم الإسلامي',
    'umm_al_qura': 'أم القرى',
    'egyptian': 'الهيئة المصرية',
    'karachi': 'كراتشي',
    'north_america': 'أمريكا الشمالية',
  };
  String m = 'muslim_world_league';
  bool hanafi = false;
  DateTime now = DateTime.now();
  Timer? t;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((s) {
      if (!mounted) return;
      setState(() {
        m = s.getString('method') ?? m;
        hanafi = s.getBool('hanafi') ?? false;
      });
    });
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  CalculationParameters params() {
    final cm = switch (m) {
      'umm_al_qura' => CalculationMethod.umm_al_qura,
      'egyptian' => CalculationMethod.egyptian,
      'karachi' => CalculationMethod.karachi,
      'north_america' => CalculationMethod.north_america,
      _ => CalculationMethod.muslim_world_league,
    };
    final p = cm.getParameters();
    p.madhab = hanafi ? Madhab.hanafi : Madhab.shafi;
    return p;
  }

  List<MapEntry<String, DateTime>> times(DateTime day) {
    final p = PrayerTimes(widget.coords, DateComponents.from(day), params());
    DateTime lt(DateTime? d) => d!.toLocal();
    return [
      MapEntry('الفجر', lt(p.fajr)),
      MapEntry('الشروق', lt(p.sunrise)),
      MapEntry('الظهر', lt(p.dhuhr)),
      MapEntry('العصر', lt(p.asr)),
      MapEntry('المغرب', lt(p.maghrib)),
      MapEntry('العشاء', lt(p.isha)),
    ];
  }

  String two(int n) => arNum(n.toString().padLeft(2, '0'));

  @override
  Widget build(BuildContext context) {
    final today = times(now);
    MapEntry<String, DateTime>? next;
    for (final e in today) {
      if (e.value.isAfter(now)) {
        next = e;
        break;
      }
    }
    next ??= times(now.add(const Duration(days: 1))).first;
    final nx = next;
    final diff = nx.value.difference(now);
    final cd =
        '${two(diff.inHours)}:${two(diff.inMinutes % 60)}:${two(diff.inSeconds % 60)}';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: kGreen,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text('الصلاة القادمة: ${nx.key}',
                  style: const TextStyle(color: Colors.white70, fontSize: 16)),
              const SizedBox(height: 8),
              Text(cd,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(fmtTime(nx.value),
                  style: const TextStyle(color: Colors.white, fontSize: 18)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        ...today.map((e) {
          final isNext = e.key == nx.key && e.value == nx.value;
          return Card(
            color: isNext ? Colors.green.shade50 : null,
            child: ListTile(
              title: Text(e.key,
                  style: TextStyle(
                      fontWeight: isNext ? FontWeight.bold : FontWeight.normal)),
              trailing: Text(fmtTime(e.value),
                  style: const TextStyle(fontSize: 18)),
            ),
          );
        }),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: m,
          decoration: const InputDecoration(
              labelText: 'طريقة الحساب', border: OutlineInputBorder()),
          items: methods.entries
              .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) async {
            if (v == null) return;
            setState(() => m = v);
            (await SharedPreferences.getInstance()).setString('method', v);
          },
        ),
        SwitchListTile(
          title: const Text('العصر على المذهب الحنفي'),
          value: hanafi,
          onChanged: (v) async {
            setState(() => hanafi = v);
            (await SharedPreferences.getInstance()).setBool('hanafi', v);
          },
        ),
      ],
    );
  }
}

// ---------- القرآن ----------

class QuranPage extends StatelessWidget {
  const QuranPage({super.key});
  @override
  Widget build(BuildContext context) => LoadView(
        load: () => getJson('https://api.alquran.cloud/v1/surah'),
        builder: (c, d) => SurahList(list: d as List),
      );
}

class SurahList extends StatefulWidget {
  final List list;
  const SurahList({super.key, required this.list});
  @override
  State<SurahList> createState() => _SurahListState();
}

class _SurahListState extends State<SurahList> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final items = widget.list
        .where((s) => s['name'].toString().contains(q.trim()))
        .toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'ابحث عن سورة',
              border: OutlineInputBorder()),
          onChanged: (v) => setState(() => q = v),
        ),
      ),
      Expanded(
        child: ListView.builder(
          itemCount: items.length,
          itemBuilder: (c, i) {
            final s = items[i];
            return ListTile(
              leading: CircleAvatar(
                  backgroundColor: Colors.green.shade50,
                  child: Text(arNum(s['number']))),
              title: Text(s['name'], style: const TextStyle(fontSize: 18)),
              subtitle: Text(
                  '${arNum(s['numberOfAyahs'])} آية - ${s['revelationType'] == 'Meccan' ? 'مكية' : 'مدنية'}'),
              onTap: () => Navigator.push(
                  c,
                  MaterialPageRoute(
                      builder: (_) => SurahPage(
                          number: s['number'], name: s['name'].toString()))),
            );
          },
        ),
      ),
    ]);
  }
}

class SurahPage extends StatelessWidget {
  final int number;
  final String name;
  const SurahPage({super.key, required this.number, required this.name});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(name),
          centerTitle: true,
          backgroundColor: kGreen,
          foregroundColor: Colors.white),
      body: LoadView(
        load: () =>
            getJson('https://api.alquran.cloud/v1/surah/$number/quran-uthmani'),
        builder: (c, d) {
          final ayahs = d['ayahs'] as List;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text.rich(
                TextSpan(
                  style: const TextStyle(fontSize: 26, height: 2.2),
                  children: [
                    for (final a in ayahs) ...[
                      TextSpan(text: '${a['text']} '),
                      TextSpan(
                          text: '﴿${arNum(a['numberInSurah'])}﴾ ',
                          style: const TextStyle(color: kGreen, fontSize: 22)),
                    ]
                  ],
                ),
                textAlign: TextAlign.justify,
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------- الأذكار ----------

class Z {
  final String t;
  final int n;
  const Z(this.t, this.n);
}

const azkar = <String, List<Z>>{
  'أذكار الصباح والمساء': [
    Z('اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ ۚ لَّهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ ۗ مَن ذَا الَّذِي يَشْفَعُ عِندَهُ إِلَّا بِإِذْنِهِ ۚ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ ۖ وَلَا يُحِيطُونَ بِشَيْءٍ مِّنْ عِلْمِهِ إِلَّا بِمَا شَاءَ ۚ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ ۖ وَلَا يَئُودُهُ حِفْظُهُمَا ۚ وَهُوَ الْعَلِيُّ الْعَظِيمُ', 1),
    Z('بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ', 3),
    Z('رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا', 3),
    Z('لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 10),
    Z('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 100),
    Z('أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ', 100),
  ],
  'أذكار بعد الصلاة': [
    Z('أَسْتَغْفِرُ اللَّهَ', 3),
    Z('اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ', 1),
    Z('سُبْحَانَ اللَّهِ', 33),
    Z('الْحَمْدُ لِلَّهِ', 33),
    Z('اللَّهُ أَكْبَرُ', 33),
    Z('لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', 1),
  ],
  'أذكار النوم': [
    Z('بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا', 1),
    Z('اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ', 3),
    Z('سُبْحَانَ اللَّهِ', 33),
    Z('الْحَمْدُ لِلَّهِ', 33),
    Z('اللَّهُ أَكْبَرُ', 34),
  ],
};

class AzkarPage extends StatelessWidget {
  const AzkarPage({super.key});
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: azkar.entries
          .map((e) => Card(
                child: ExpansionTile(
                  title: Text(e.key,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18)),
                  children: e.value.map((z) => ZikrCard(z: z)).toList(),
                ),
              ))
          .toList(),
    );
  }
}

class ZikrCard extends StatefulWidget {
  final Z z;
  const ZikrCard({super.key, required this.z});
  @override
  State<ZikrCard> createState() => _ZikrCardState();
}

class _ZikrCardState extends State<ZikrCard> {
  late int left = widget.z.n;
  @override
  Widget build(BuildContext context) {
    final done = left == 0;
    return InkWell(
      onTap: () {
        if (left > 0) {
          HapticFeedback.lightImpact();
          setState(() => left--);
        }
      },
      onLongPress: () => setState(() => left = widget.z.n),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: done ? Colors.green.shade50 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(children: [
          Text(widget.z.t,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, height: 1.9)),
          const SizedBox(height: 8),
          done
              ? const Icon(Icons.check_circle, color: kGreen)
              : Text('المتبقي: ${arNum(left)}  (اضغط للعد)',
                  style: const TextStyle(color: kGreen)),
        ]),
      ),
    );
  }
}

// ---------- السبحة ----------

class TasbihPage extends StatefulWidget {
  const TasbihPage({super.key});
  @override
  State<TasbihPage> createState() => _TasbihPageState();
}

class _TasbihPageState extends State<TasbihPage> {
  int count = 0;
  SharedPreferences? sp;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((s) {
      sp = s;
      if (mounted) setState(() => count = s.getInt('tasbih') ?? 0);
    });
  }

  void set(int v) {
    setState(() => count = v);
    sp?.setInt('tasbih', v);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              set(count + 1);
            },
            child: Container(
              width: 240,
              height: 240,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: kGreen),
              alignment: Alignment.center,
              child: Text(arNum(count),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 72,
                      fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 24),
          const Text('اضغط الدائرة للتسبيح'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => set(0),
            icon: const Icon(Icons.refresh),
            label: const Text('تصفير'),
          ),
        ],
      ),
    );
  }
}

// ---------- القبلة ----------

class QiblaPage extends StatelessWidget {
  const QiblaPage({super.key});
  @override
  Widget build(BuildContext context) => LoadView(
        load: getCoords,
        builder: (c, d) => QiblaBody(dir: Qibla(d as Coordinates).direction),
      );
}

class QiblaBody extends StatelessWidget {
  final double dir;
  const QiblaBody({super.key, required this.dir});

  @override
  Widget build(BuildContext context) {
    final stream = FlutterCompass.events;
    if (stream == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
              'جهازك لا يحتوي على حساس بوصلة.\nاتجاه القبلة من الشمال: ${arNum(dir.round())}°',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20)),
        ),
      );
    }
    return StreamBuilder<CompassEvent>(
      stream: stream,
      builder: (c, s) {
        final h = s.data?.heading;
        if (h == null) {
          return Center(
            child: s.hasError
                ? const Text('تعذّرت قراءة البوصلة')
                : const CircularProgressIndicator(),
          );
        }
        var diff = (dir - h) % 360;
        if (diff > 180) diff -= 360;
        final ok = diff.abs() < 5;
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.rotate(
                angle: diff * math.pi / 180,
                child: Icon(Icons.navigation,
                    size: 220, color: ok ? kGreen : Colors.grey.shade600),
              ),
              const SizedBox(height: 16),
              Text(ok ? 'أنت باتجاه القبلة ✓' : 'أدر الجهاز حتى يشير السهم للأعلى',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: ok ? kGreen : null)),
              const SizedBox(height: 8),
              Text('زاوية القبلة: ${arNum(dir.round())}°'),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text('أمسك الجهاز بشكل أفقي وابتعد عن المعادن والمغانط',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey)),
              ),
            ],
          ),
        );
      },
    );
  }
}
