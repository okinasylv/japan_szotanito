import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:csv/csv.dart';
import 'package:flip_card/flip_card.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const JapanTanuloApp());

class Word {
  final String kanji;
  final String kana;
  final String hungarian;
  final String level;
  final String category;

  Word({
    required this.kanji,
    required this.kana,
    required this.hungarian,
    required this.level,
    required this.category,
  });
}

class JapanTanuloApp extends StatelessWidget {
  const JapanTanuloApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red),
        useMaterial3: true,
      ),
      home: const MainMenu(),
    );
  }
}

class MainMenu extends StatefulWidget {
  const MainMenu({super.key});

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  String selectedLevel = "N5";
  List<Word> allWords = [];
  bool isLoading = true;
  int dailyQuota = 10;
  int learnedToday = 0;

  @override
  void initState() {
    super.initState();
    loadAppData();
  }

  // Adatok betöltése a memóriából és a CSV-ből
  Future<void> loadAppData() async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toString().substring(0, 10);
    
    setState(() {
      dailyQuota = prefs.getInt('daily_quota') ?? 10;
      learnedToday = prefs.getInt('learned_$today') ?? 0;
    });
    
    await loadCSV();
  }

  Future<void> loadCSV() async {
    try {
      final rawData = await rootBundle.loadString("assets/szotar.csv");
      List<List<dynamic>> listData = const CsvToListConverter().convert(rawData);
      List<Word> tempWords = [];
      for (var i = 1; i < listData.length; i++) {
        if (listData[i].length < 5) continue;
        tempWords.add(Word(
          kanji: listData[i][0].toString(),
          kana: listData[i][1].toString(),
          hungarian: listData[i][2].toString(),
          level: listData[i][3].toString(),
          category: listData[i][4].toString(),
        ));
      }
      setState(() {
        allWords = tempWords;
        isLoading = false;
      });
    } catch (e) {
      debugPrint("CSV Hiba: $e");
    }
  }

  void _showQuotaDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text("Beállítások"),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text("Napi cél: $dailyQuota új szó"),
                Slider(
                  value: dailyQuota.toDouble(),
                  min: 5,
                  max: 50,
                  divisions: 9,
                  label: dailyQuota.toString(),
                  onChanged: (val) {
                    setDialogState(() => dailyQuota = val.toInt());
                  },
                ),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setInt('daily_quota', dailyQuota);
                  setState(() {}); // Főképernyő frissítése
                  Navigator.pop(context);
                },
                child: const Text("Mentés"),
              ),
            ],
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    var categories = allWords
        .where((w) => w.level == selectedLevel)
        .map((w) => w.category)
        .toSet()
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Japán Szótanító"),
        centerTitle: true,
        actions: [IconButton(icon: const Icon(Icons.settings), onPressed: _showQuotaDialog)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: LinearPercentIndicator(
              lineHeight: 25.0,
              percent: (learnedToday / dailyQuota).clamp(0.0, 1.0),
              center: Text("Mai haladás: $learnedToday / $dailyQuota új szó"),
              progressColor: learnedToday >= dailyQuota ? Colors.green : Colors.orange,
              backgroundColor: Colors.grey[200],
              barRadius: const Radius.circular(10),
              animation: true,
              animateFromLastPercent: true,
            ),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: "N5", label: Text("N5")),
              ButtonSegment(value: "N4", label: Text("N4")),
            ],
            selected: {selectedLevel},
            onSelectionChanged: (val) => setState(() => selectedLevel = val.first),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.builder(
              itemCount: categories.length,
              itemBuilder: (context, index) {
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: ListTile(
                    leading: const Icon(Icons.menu_book, color: Colors.red),
                    title: Text(categories[index]),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final filtered = allWords
                          .where((w) => w.level == selectedLevel && w.category == categories[index])
                          .toList();
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (c) => StudyScreen(words: filtered)),
                      );
                      loadAppData(); // Visszatéréskor frissítjük a statisztikát
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class StudyScreen extends StatefulWidget {
  final List<Word> words;
  const StudyScreen({super.key, required this.words});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  int currentIndex = 0;
  GlobalKey<FlipCardState> cardKey = GlobalKey<FlipCardState>();
  int currentScore = 0;

  @override
  void initState() {
    super.initState();
    _updateCurrentScore();
  }

  Future<void> _updateCurrentScore() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      currentScore = prefs.getInt(widget.words[currentIndex].kanji) ?? 0;
    });
  }

  Future<void> markAsLearned(bool status) async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toString().substring(0, 10);
    String kanji = widget.words[currentIndex].kanji;

    if (status) {
      int score = prefs.getInt(kanji) ?? 0;
      if (score == 0) {
        int todayTotal = prefs.getInt('learned_$today') ?? 0;
        await prefs.setInt('learned_$today', todayTotal + 1);
      }
      await prefs.setInt(kanji, score + 1);
    } else {
      await prefs.setInt(kanji, 0);
    }

    if (currentIndex < widget.words.length - 1) {
      setState(() {
        currentIndex++;
        if (cardKey.currentState?.isFront == false) cardKey.currentState?.toggleCard();
      });
      _updateCurrentScore();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.words[currentIndex];
    return Scaffold(
      appBar: AppBar(
        title: Text("Tudásszint: $currentScore"),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const Spacer(),
          FlipCard(
            key: cardKey,
            front: Container(
              width: 320,
              height: 400,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(25),
                boxShadow: const [BoxShadow(blurRadius: 15, color: Colors.black12)],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(word.kanji, style: const TextStyle(fontSize: 70, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Text(word.kana, style: const TextStyle(fontSize: 28, color: Colors.grey, fontStyle: FontStyle.italic)),
                ],
              ),
            ),
            back: Container(
              width: 320,
              height: 400,
              decoration: BoxDecoration(
                color: Colors.redAccent,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Text(
                    word.hungarian,
                    style: const TextStyle(fontSize: 45, color: Colors.white, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 50),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => markAsLearned(false),
                  icon: const Icon(Icons.close, color: Colors.white),
                  label: const Text("Nem megy", style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.all(15)),
                ),
                ElevatedButton.icon(
                  onPressed: () => markAsLearned(true),
                  icon: const Icon(Icons.check, color: Colors.white),
                  label: const Text("Tudtam", style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.all(15)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}