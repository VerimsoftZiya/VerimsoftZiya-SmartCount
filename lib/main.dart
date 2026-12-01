import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'data_page.dart';
import 'excel_format.dart';
import 'saved_page.dart';
import 'scan_page.dart';
import 'settings_page.dart';
import 'version.dart';

const appName = 'Smart & Fast Count';
const teal = Color(0xFF00A6A6);
const tealDark = Color(0xFF006D6D);

void main() => runApp(MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: teal, primary: teal),
          appBarTheme: const AppBarTheme(backgroundColor: teal, foregroundColor: Colors.white),
          useMaterial3: true),
      home: const Home(),
    ));

// ---------- Veri modeli ----------
class V {
  String code, name, color, size;
  List<String> a; // Ozellik1Kod, Ozellik1Ad ... Ozellik4Ad
  List<String> bc = [];
  V(this.code, this.name, this.color, this.size, this.a);
}

class L {
  String bc, dep, loc;
  int q;
  bool undef;
  L(this.bc, this.dep, this.loc, this.q, this.undef);
  Map toJson() => {'bc': bc, 'dep': dep, 'loc': loc, 'q': q, 'u': undef};
  factory L.fromJson(Map j) => L(j['bc'], j['dep'], j['loc'], j['q'], j['u']);
}

Map<String, V> byBarcode = {};
String device = '', user = '', dataPath = '';
late SharedPreferences prefs;

List<String> getDepots() => prefs.getStringList('depots') ?? List.generate(21, (i) => '07${(i + 1).toString().padLeft(2, '0')}');
Future<void> setDepots(List<String> l) => prefs.setStringList('depots', l);
String countMode() => prefs.getString('mode') ?? 'merge'; // merge | each

// ---------- Ağır işler (arka plan isolate'ında çalışır, ekran donmaz) ----------
const hdr = [
  'UrunKodu', 'UrunAdi', 'Renk', 'Beden', 'Ozellik1Kod', 'Ozellik1Ad', 'Ozellik2Kod', 'Ozellik2Ad',
  'Ozellik3Kod', 'Ozellik3Ad', 'Ozellik4Kod', 'Ozellik4Ad', 'Barkod1', 'Barkod2', 'Barkod3', 'Barkod4'
];

String cellStr(CellValue? v) {
  if (v == null) return '';
  if (v is DoubleCellValue) {
    final d = v.value;
    return d == d.truncateToDouble() ? d.toInt().toString() : d.toString();
  }
  if (v is IntCellValue) return v.value.toString();
  if (v is TextCellValue) return v.value.toString();
  return v.toString();
}

List<List<String>> readTable(String path) {
  final bytes = File(path).readAsBytesSync();
  if (path.toLowerCase().endsWith('.xlsx')) {
    final x = Excel.decodeBytes(bytes);
    return x.tables.values.first.rows.map((r) => r.map((c) => cellStr(c?.value)).toList()).toList();
  }
  final t = utf8.decode(bytes, allowMalformed: true).replaceAll('\uFEFF', '');
  final nl = t.indexOf('\n');
  final d = (nl < 0 ? t : t.substring(0, nl)).contains(';') ? ';' : ',';
  return const CsvToListConverter(shouldParseNumbers: false)
      .convert(t, fieldDelimiter: d, eol: '\n')
      .map((r) => r.map((e) => e.toString()).toList())
      .toList();
}

class PRow {
  final List<String> info; // 12 alan: kod, ad, renk, beden, 4x(özellik kod+ad)
  final List<String> bcs = [];
  PRow(this.info);
}

String _norm(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Dosyayı ürün (kod|renk|beden) bazında okur. Hem yeni (Barkod1..4) hem eski (tek "Barkod" kolonlu, ürün başına
/// birden çok satır) dosyaları okur; aynı ürünün satırlarını birleştirir. Döner: (ürünler, okunan satır, geçersiz satır)
(Map<String, PRow>, int, int) readVariants(String path) {
  final t = readTable(path);
  final out = <String, PRow>{};
  if (t.isEmpty) return (out, 0, 0);
  final h = t.first.map(_norm).toList();
  int ix(String n) => h.indexOf(n);
  const infoNames = [
    'urunkodu', 'urunadi', 'renk', 'beden', 'ozellik1kod', 'ozellik1ad', 'ozellik2kod', 'ozellik2ad',
    'ozellik3kod', 'ozellik3ad', 'ozellik4kod', 'ozellik4ad'
  ];
  final named = infoNames.every((n) => ix(n) >= 0);
  final infoIdx = named ? infoNames.map(ix).toList() : List.generate(12, (i) => i);
  final bcIdx = <int>[];
  for (final n in ['barkod1', 'barkod2', 'barkod3', 'barkod4']) {
    if (ix(n) >= 0) bcIdx.add(ix(n));
  }
  if (bcIdx.isEmpty) {
    if (ix('barkod') >= 0) {
      bcIdx.add(ix('barkod'));
    } else if (!named) {
      bcIdx.addAll([12, 13, 14, 15]);
    }
  }
  int rows = 0, bad = 0;
  for (final r in t.skip(1)) {
    String g(int i) => i < r.length ? r[i].trim() : '';
    final info = infoIdx.map(g).toList();
    if (info[0].isEmpty) {
      if (r.any((c) => c.trim().isNotEmpty)) bad++;
      continue;
    }
    rows++;
    final p = out.putIfAbsent('${info[0]}|${info[2]}|${info[3]}', () => PRow(info));
    for (final i in bcIdx) {
      final b = g(i);
      if (b.isNotEmpty) p.bcs.add(b);
    }
  }
  return (out, rows, bad);
}

/// Dosyayı veri deposuna işler. update=false: ilk yükleme. update=true: var olan ürünleri günceller, yenileri ekler.
/// Bir ürün satırında en fazla 4 barkod olur. Bir barkod hiçbir zaman iki ayrı ürün satırında bulunamaz.
/// Döner: [okunan satır, eklenen, güncellenen, çakışan/tekrar barkod, geçersiz, 4'ten fazla barkod, ürün sayısı, barkod sayısı]
List<int> importJob(String src, String dst, bool update) {
  final (fv, rowCount, bad0) = readVariants(src);
  int added = 0, updated = 0, dup = 0, over = 0, bad = bad0;
  final rowsMap = <String, List<String>>{}; // ürün anahtarı -> 16 alan (12 bilgi + 4 barkod)
  final owner = <String, String>{}; // barkod -> ürün anahtarı
  List<String> pad(List<String> b) => [...b, ...List.filled(4 - b.length, '')];
  if (update && File(dst).existsSync()) {
    final (ex, _, _) = readVariants(dst);
    ex.forEach((k, p) {
      final b = <String>[];
      for (final x in p.bcs) {
        if (!owner.containsKey(x) && b.length < 4) {
          owner[x] = k;
          b.add(x);
        }
      }
      rowsMap[k] = [...p.info, ...pad(b)];
    });
  }
  for (final e in fv.entries) {
    final key = e.key, p = e.value;
    final seen = <String>{};
    final ok = <String>[];
    for (final b in p.bcs) {
      if (!seen.add(b)) {
        dup++; // aynı barkod dosyada tekrar ediyor
        continue;
      }
      final ow = owner[b];
      if (ow != null && ow != key) {
        dup++; // barkod başka bir ürün satırına ait
        continue;
      }
      ok.add(b);
    }
    final exists = rowsMap.containsKey(key);
    if (exists && !update) {
      dup++;
      continue;
    }
    if (!exists && ok.isEmpty) {
      bad++; // geçerli hiç barkodu kalmadı
      continue;
    }
    if (ok.length > 4) {
      over += ok.length - 4;
      ok.removeRange(4, ok.length);
    }
    if (exists) {
      final old = rowsMap[key]!;
      if (ok.isEmpty) {
        rowsMap[key] = [...p.info, ...old.sublist(12)]; // yalnızca bilgi güncellenir, barkodlar kalır
      } else {
        for (final o in old.sublist(12)) {
          if (o.isNotEmpty && owner[o] == key) owner.remove(o);
        }
        for (final b in ok) {
          owner[b] = key;
        }
        rowsMap[key] = [...p.info, ...pad(ok)];
      }
      updated++;
    } else {
      for (final b in ok) {
        owner[b] = key;
      }
      rowsMap[key] = [...p.info, ...pad(ok)];
      added++;
    }
  }
  File(dst).writeAsStringSync(const ListToCsvConverter(fieldDelimiter: ';').convert([hdr, ...rowsMap.values]));
  return [rowCount, added, updated, dup, bad, over, rowsMap.length, owner.length];
}

Map<String, V> loadMap(String path) {
  final out = <String, V>{};
  if (!File(path).existsSync()) return out;
  final (fv, _, _) = readVariants(path);
  for (final p in fv.values) {
    final i = p.info;
    final v = V(i[0], i[1], i[2], i[3], i.sublist(4, 12));
    for (final b in p.bcs) {
      if (!out.containsKey(b)) {
        out[b] = v;
        v.bc.add(b);
      }
    }
  }
  return out;
}

Future<Map<String, V>> loadDataAsync() {
  final p = dataPath;
  return Isolate.run(() => loadMap(p));
}

Future<List<int>> importAsync(String src, bool update) {
  final d = dataPath;
  return Isolate.run(() => importJob(src, d, update));
}

final AudioPlayer _okPlayer = AudioPlayer();
final AudioPlayer _errPlayer = AudioPlayer();

/// Okutma sesleri: ok=true onay sesi, ok=false hata sesi. Ayarlardan kapatılabilir.
Future<void> beep(bool ok) async {
  if (!(prefs.getBool('sound') ?? true)) return;
  try {
    final p = ok ? _okPlayer : _errPlayer;
    await p.stop();
    await p.play(AssetSource(ok ? 'ok.wav' : 'error.wav'));
  } catch (_) {}
}

Future<String> ask(BuildContext context, String title, String hint) async {
  final c = TextEditingController();
  String r = '';
  while (r.isEmpty) {
    await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
              title: Text(title),
              content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam'))],
            ));
    r = c.text.trim();
  }
  return r;
}

List<L> loadLines() {
  final s = prefs.getString('lines');
  return s == null ? [] : (jsonDecode(s) as List).map((e) => L.fromJson(e)).toList();
}

// ---------- Ana ekran ----------
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool ready = false;
  String status = 'Başlatılıyor...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => boot());
  }

  Future<void> boot() async {
    prefs = await SharedPreferences.getInstance();
    dataPath = '${(await getApplicationDocumentsDirectory()).path}/urun_verisi.csv';
    device = prefs.getString('device') ?? '';
    if (device.isEmpty) {
      device = await ask(context, 'Cihaz Adı', 'Bu ad sonradan DEĞİŞTİRİLEMEZ.');
      await prefs.setString('device', device);
    }
    user = await ask(context, 'Kullanıcı Adı', 'Giriş yapan kullanıcı');
    setState(() => status = 'Ürün verisi yükleniyor...');
    byBarcode = await loadDataAsync();
    setState(() => ready = true);
  }

  void snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> openSaved() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedPage()));
    setState(() {});
  }

  Future<void> openData() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const DataPage()));
    setState(() {});
  }

  Future<void> openSettings() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()));
    setState(() {});
  }

  Future<void> openCount() async {
    if (byBarcode.isEmpty) return snack('Önce ürün verisini yükleyin');
    final r = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const CountPage()));
    setState(() {});
    if (r != null) snack(r.isEmpty ? 'Excel kaydedilemedi!' : 'Excel kaydedildi: $r');
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return Scaffold(
          body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(status),
      ])));
    }
    final open = loadLines();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [tealDark, teal, Color(0xFF7FDCDC)])),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(icon: const Icon(Icons.settings, color: Colors.white, size: 30), tooltip: 'Ayarlar', onPressed: openSettings)),
              const SizedBox(height: 8),
              Center(child: Image.asset('assets/logo_mark.png', height: 170)),
              const SizedBox(height: 8),
              const Text(appName, textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Kullanıcı: $user   •   Cihaz: $device', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const Spacer(),
              SizedBox(
                height: 80,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: tealDark),
                  onPressed: openCount,
                  icon: const Icon(Icons.fact_check, size: 32),
                  label: Text(open.isEmpty ? 'SAYIM' : 'SAYIM (devam: ${open.length} satır)', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                  onPressed: openData,
                  icon: const Icon(Icons.upload_file),
                  label: Text('Veri Yükle  (${byBarcode.length} barkod)'),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                  onPressed: openSaved,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Kaydedilen Sayımlar'),
                ),
              ),
              const Spacer(),
              Text('Versiyon $appVersion', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------- Sayım ekranı ----------
class CountPage extends StatefulWidget {
  const CountPage({super.key});
  @override
  State<CountPage> createState() => _CountPageState();
}

class _CountPageState extends State<CountPage> {
  List<L> lines = [];
  List<String> depots = [];
  String dep = '', loc = '', fb = '';
  bool add = true;
  bool kb = false; // true: elle yazma (ekran klavyesi açık)
  final scanC = TextEditingController(), locC = TextEditingController();
  final scanF = FocusNode(), locF = FocusNode();

  @override
  void initState() {
    super.initState();
    lines = loadLines(); // kaldığı yerden devam
    depots = getDepots();
    dep = prefs.getString('dep') ?? '';
    if (!depots.contains(dep)) dep = depots.isEmpty ? '' : depots.first;
    loc = prefs.getString('loc') ?? '';
    locC.text = loc;
    WidgetsBinding.instance.addPostFrameCallback((_) => scanF.requestFocus());
  }

  void snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> save() async {
    await prefs.setString('lines', jsonEncode(lines.map((e) => e.toJson()).toList()));
    await prefs.setString('dep', dep);
    await prefs.setString('loc', loc);
  }

  void openKb(FocusNode f) {
    if (kb) return;
    setState(() => kb = true);
    f.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => f.requestFocus());
  }

  void backToScanner() {
    setState(() => kb = false);
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) scanF.requestFocus();
    });
  }

  /// Lokasyon ilk okutmada kaydedilir. Sonra farklı bir lokasyon okutulursa onay sorulur.
  Future<void> setLoc(String raw) async {
    final v = raw.trim();
    if (v.isEmpty || v == loc) {
      locC.text = loc;
      backToScanner();
      return;
    }
    if (loc.isNotEmpty) {
      final ok = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AlertDialog(
                title: const Text('Lokasyon değiştirilsin mi?'),
                content: Text('Mevcut lokasyon: $loc\nYeni lokasyon: $v\n\nLokasyonu değiştirmek istediğinize emin misiniz?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hayır')),
                  FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Evet')),
                ],
              ));
      if (ok != true) {
        locC.text = loc;
        backToScanner();
        return;
      }
    }
    loc = v;
    locC.text = loc;
    backToScanner();
    await save();
    setState(() {});
  }

  Future<void> scan(String raw, {bool cam = false}) async {
    final bc = raw.trim();
    scanC.clear();
    if (kb) {
      backToScanner();
    } else {
      scanF.requestFocus();
    }
    if (bc.isEmpty) return;
    if (loc.isEmpty) return snack('Önce lokasyonu okutun (Lokasyon alanı)');
    if (depots.isEmpty) return snack('Önce Ayarlar > Depo Kodları bölümünden depo ekleyin');
    final each = countMode() == 'each'; // her okutma yeni satır
    final i = lines.indexWhere((l) => l.bc == bc && l.dep == dep && l.loc == loc);
    if (add && (i < 0 || each)) {
      final known = lines.any((l) => l.bc == bc && l.undef);
      final l = L(bc, dep, loc, 1, !byBarcode.containsKey(bc));
      lines.insert(0, l);
      fb = each ? 'Sayım: +1  (${lines.where((x) => x.bc == bc).length} satır)' : 'Sayım: 1 adet';
      await save();
      setState(() {});
      beep(!l.undef);
      if (l.undef && !known) {
        final goOn = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => AlertDialog(
                  title: const Text('Tanımsız Barkod'),
                  content: Text('Tanımsız barkod okuttunuz:\n$bc\n\nDevam etmek istiyor musunuz?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hayır')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Evet')),
                  ],
                ));
        if (goOn != true) {
          // Hayır: barkod sayımdan çıkarılır, sayım listesine dönülür
          lines.remove(l);
          fb = '';
          await save();
          setState(() {});
          if (cam && mounted) Navigator.of(context).pop();
          return;
        }
      }
    } else if (i < 0) {
      return snack('Bu barkod için satır yok');
    } else if (each) {
      lines.removeAt(i);
      fb = 'Sayım: -1';
      beep(true);
    } else {
      final n = lines[i].q + (add ? 1 : -1);
      if (n < 0) return snack('Miktar 0\'ın altına inemez');
      lines[i].q = n;
      fb = 'Sayım: $n adet';
      beep(!lines[i].undef);
    }
    HapticFeedback.lightImpact();
    await save();
    setState(() {});
    scanF.requestFocus();
  }

  Future<void> camLoc() async {
    final c = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage(title: 'Lokasyon barkodunu okutun')));
    if (c != null) await setLoc(c);
  }

  Future<void> camProd() async {
    if (loc.isEmpty) return snack('Önce lokasyonu okutun (Lokasyon alanındaki kamera düğmesi)');
    if (depots.isEmpty) return snack('Önce Ayarlar > Depo Kodları bölümünden depo ekleyin');
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ScanPage(
                title: 'Ürün barkodlarını okutun',
                onCode: (c) => scan(c, cam: true),
                lookup: (c) {
                  final v = byBarcode[c];
                  return v == null ? null : '${v.name} ${v.color} ${v.size}'.trim();
                },
                isAdd: () => add,
                feedback: () =>
                    'Depo $dep  •  Lokasyon: $loc  •  ${add ? "EKLE" : "ÇIKAR"}\n$fb')));
    setState(() {});
    scanF.requestFocus();
  }

  Future<void> showInfo(L l) async {
    final v = byBarcode[l.bc];
    final a = v?.a ?? List.filled(8, '');
    String at(int i) {
      final c = a[i * 2], n = a[i * 2 + 1];
      if (c.isEmpty && n.isEmpty) return '';
      return n.isEmpty ? c : (c.isEmpty ? n : '$c - $n');
    }

    Widget row(String k, String val) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 108, child: Text(k, style: const TextStyle(color: Colors.black54, fontSize: 13))),
            Expanded(child: Text(val.isEmpty ? '-' : val, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    final act = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Row(children: [
                IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Geri', onPressed: () => Navigator.pop(ctx)),
                const Expanded(child: Text('Ürün Bilgisi')),
              ]),
              content: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (v == null)
                  const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Text('TANIMSIZ BARKOD', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
                row('Okutulan barkod', l.bc),
                row('Ürün kodu', v?.code ?? ''),
                row('Ürün adı', v?.name ?? ''),
                row('Renk', v?.color ?? ''),
                row('Beden', v?.size ?? ''),
                row('Özellik 1', at(0)),
                row('Özellik 2', at(1)),
                row('Özellik 3', at(2)),
                row('Özellik 4', at(3)),
                row('Tanımlı barkodlar', v == null ? '' : v.bc.join('\n')),
                row('Depo', l.dep),
                row('Lokasyon', l.loc),
                row('Miktar', '${l.q}'),
              ])),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Geri')),
                FilledButton(onPressed: () => Navigator.pop(ctx, 'edit'), child: const Text('Miktarı Düzenle')),
              ],
            ));
    if (act == 'edit') await editQty(l);
    scanF.requestFocus();
  }

  Future<void> editQty(L l) async {
    final c = TextEditingController(text: '${l.q}');
    await showDialog(
        context: context,
        builder: (_) => AlertDialog(
              title: Text(l.bc),
              content: TextField(controller: c, keyboardType: TextInputType.number, autofocus: true),
              actions: [
                TextButton(
                    onPressed: () {
                      lines.remove(l);
                      Navigator.pop(context);
                    },
                    child: const Text('Satırı Sil')),
                FilledButton(
                    onPressed: () {
                      l.q = (int.tryParse(c.text) ?? l.q).clamp(0, 999999);
                      Navigator.pop(context);
                    },
                    child: const Text('Kaydet')),
              ],
            ));
    await save();
    setState(() {});
    scanF.requestFocus();
  }

  Future<void> finish() async {
    if (lines.isEmpty) return snack('Sayım boş');
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
              title: const Text('Sayımı kaydet?'),
              content: const Text('Excel oluşturulacak, sayım temizlenecek ve ana ekrana dönülecek.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Kaydet')),
              ],
            ));
    if (ok != true) return;
    final path = await exportExcel();
    if (path.isEmpty) return snack('Excel kaydedilmedi (iptal edildi veya yazılamadı), sayım silinmedi');
    await saveRecord(path);
    lines.clear();
    loc = '';
    fb = '';
    await save();
    if (mounted) Navigator.pop(context, path);
  }

  Future<void> saveRecord(String xlsx) async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/sayimlar');
    await d.create(recursive: true);
    final base = 'kayit_${DateTime.now().millisecondsSinceEpoch}';
    final rec = {
      'ts': DateTime.now().toIso8601String(),
      'xlsx': xlsx,
      'user': user,
      'device': device,
      'deps': lines.map((l) => l.dep).toSet().join(', '),
      'lines': lines.map((l) {
        final v = byBarcode[l.bc];
        return {...l.toJson(), 'n': v == null ? '' : '${v.name} ${v.color} ${v.size}'};
      }).toList(),
    };
    await File('${d.path}/$base.json').writeAsString(jsonEncode(rec));
  }

  /// Sayım çıktısı: sabit 44 kolonlu Excel şablonu (excel_format.dart). Başlıklar asla değişmez.
  /// Her satır bir okutma satırıdır (barkod + depo + lokasyon). Miktarı 0 olan satırlar yazılmaz.
  Future<String> exportExcel() async {
    final x = Excel.createExcel();
    x.rename('Sheet1', excelSheetName);
    final sh = x[excelSheetName];
    final n = excelHeaders.length;
    final gray = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#D3D3D3'));
    final red = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#FFC7CE'), fontColorHex: ExcelColor.fromHexString('#9C0006'));
    sh.appendRow(excelHeaders.map((e) => TextCellValue(e)).toList());
    for (var c = 0; c < n; c++) {
      sh.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).cellStyle = gray;
    }
    CellValue? cv(dynamic c) => (c == null || c == '') ? null : (c is int ? IntCellValue(c) : TextCellValue('$c'));
    for (final l in lines.reversed) {
      // okutma sırasıyla (en eski önce)
      if (l.q <= 0) continue;
      final v = l.undef ? null : byBarcode[l.bc];
      final a = v?.a ?? List.filled(8, '');
      final row = List<dynamic>.filled(n, null);
      row[colBarcode] = l.bc;
      row[colItemType] = 1;
      row[colItemCode] = v?.code;
      row[colColor] = v?.color;
      row[colDim1] = v?.size;
      row[colQty1] = l.q;
      row[colLineDesc] = '${l.loc} - $device - $user';
      row[colUnit] = 'AD';
      // ITAtt01..ITAtt10 (Y kolonundan itibaren): ürün adı, özellik 1-4 (kod+ad), depo
      final att = [v?.name, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], l.dep];
      for (var i = 0; i < att.length; i++) {
        row[colAtt01 + i] = att[i];
      }
      sh.appendRow(row.map(cv).toList());
      if (v == null) {
        for (var c = 0; c < n; c++) {
          sh.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: sh.maxRows - 1)).cellStyle = red;
        }
      }
    }
    final t = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    final name = 'Sayim_${dep.isEmpty ? 'X' : dep}_${t.year}${p(t.month)}${p(t.day)}_${p(t.hour)}${p(t.minute)}${p(t.second)}.xlsx';
    final bytes = Uint8List.fromList(x.encode()!);
    try {
      final picked = await FilePicker.platform.saveFile(
          dialogTitle: 'Excel dosyasını nereye kaydedeceksiniz?',
          fileName: name,
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['xlsx']);
      return picked ?? '';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sayım  •  $user', style: const TextStyle(fontSize: 16)),
        actions: [TextButton.icon(onPressed: finish, icon: const Icon(Icons.save, color: Colors.white), label: const Text('KAYDET', style: TextStyle(color: Colors.white)))],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(children: [
            depots.isEmpty
                ? const InputDecorator(
                    decoration: InputDecoration(labelText: 'Depo Kodu', border: OutlineInputBorder(), isDense: true),
                    child: Text('Depo yok: Ayarlar > Depo Kodları', style: TextStyle(color: Colors.red)))
                : DropdownButtonFormField<String>(
                    value: dep,
                    decoration: const InputDecoration(labelText: 'Depo Kodu', border: OutlineInputBorder(), isDense: true),
                    items: depots.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (v) {
                      setState(() => dep = v!);
                      save();
                    },
                  ),
            const SizedBox(height: 8),
            TextField(
              controller: locC,
              focusNode: locF,
              keyboardType: kb ? TextInputType.text : TextInputType.none,
              onTap: () => openKb(locF),
              decoration: InputDecoration(
                  labelText: 'Lokasyon (okut / yaz / kamera)',
                  prefixIcon: const Icon(Icons.place),
                  suffixIcon: IconButton(icon: const Icon(Icons.photo_camera), tooltip: 'Kamera ile okut', onPressed: camLoc),
                  border: const OutlineInputBorder(),
                  isDense: true),
              onSubmitted: setLoc,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('EKLE'), icon: Icon(Icons.add)),
                  ButtonSegment(value: false, label: Text('ÇIKAR'), icon: Icon(Icons.remove)),
                ],
                selected: {add},
                onSelectionChanged: (s) {
                  setState(() => add = s.first);
                  scanF.requestFocus();
                },
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: scanC,
              focusNode: scanF,
              keyboardType: kb ? TextInputType.text : TextInputType.none,
              onTap: () => openKb(scanF),
              decoration: InputDecoration(
                  labelText: 'Ürün barkodu (okut / yaz / kamera)',
                  prefixIcon: const Icon(Icons.qr_code_scanner),
                  suffixIcon: IconButton(icon: const Icon(Icons.photo_camera), tooltip: 'Kamera ile okut', onPressed: camProd),
                  border: const OutlineInputBorder(),
                  isDense: true),
              onSubmitted: scan,
            ),
          ]),
        ),
        Container(
          margin: const EdgeInsets.only(top: 8),
          color: teal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: const Row(children: [
            Expanded(flex: 3, child: Text('Barkod', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            Expanded(flex: 4, child: Text('Ürün Adı', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
            Text('Miktar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ]),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: lines.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final l = lines[i];
              final v = byBarcode[l.bc];
              final c = l.undef ? Colors.red.shade900 : Colors.black87;
              return InkWell(
                onTap: () => showInfo(l),
                child: Container(
                  color: l.undef ? const Color(0xFFFFC7CE) : (i.isEven ? const Color(0xFFE6F7F7) : Colors.white),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    Expanded(flex: 3, child: Text(l.bc, style: TextStyle(color: c, fontSize: 13))),
                    Expanded(
                        flex: 4,
                        child: Text(v == null ? 'TANIMSIZ' : '${v.name} ${v.color} ${v.size}',
                            style: TextStyle(color: c, fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis)),
                    SizedBox(width: 48, child: Text('${l.q}', textAlign: TextAlign.right, style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 16))),
                  ]),
                ),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Text('Toplam: ${lines.fold<int>(0, (s, l) => s + l.q)}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              FilledButton.icon(onPressed: finish, icon: const Icon(Icons.save), label: const Text('Kaydet')),
            ]),
          ),
        ),
      ]),
    );
  }
}
