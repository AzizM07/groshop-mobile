"""GROSHOP mobile v90 : l'écran de recherche affiche TOUJOURS l'historique (local + serveur).
Depuis la racine du projet : python patch_historique.py"""
from pathlib import Path

p = Path('lib/features/search/search_entry_screen.dart')
s = p.read_text(encoding='utf-8')
if '_localKey' in s:
    print('déjà appliqué'); raise SystemExit

def rep(old, new):
    global s
    if old not in s:
        raise SystemExit('ERREUR : ancrage introuvable :\n' + old[:80] + '\n(rien modifié)')
    s = s.replace(old, new, 1)

rep("import 'package:image_picker/image_picker.dart';\n",
    "import 'package:image_picker/image_picker.dart';\nimport 'package:shared_preferences/shared_preferences.dart';\n")

rep("""  Future<void> _loadRecent() async {
    final r = await ref.read(searchApiProvider).recentSearches();
    if (mounted) setState(() => _recent = r);
  }
""", """  // Historique : toujours gardé sur le téléphone (même sans compte) + fusionné avec celui du serveur.
  static const _localKey = 'recent_searches_local';

  Future<List<String>> _readLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getStringList(_localKey) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  Future<void> _saveLocal(String term) async {
    try {
      final p = await SharedPreferences.getInstance();
      final cur = p.getStringList(_localKey) ?? <String>[];
      final next = <String>[term, ...cur.where((e) => e.toLowerCase() != term.toLowerCase())];
      await p.setStringList(_localKey, next.take(20).toList());
    } catch (_) {}
  }

  List<String> _merge(List<String> a, List<String> b) {
    final seen = <String>{};
    final out = <String>[];
    for (final t in [...a, ...b]) {
      final k = t.trim().toLowerCase();
      if (k.isEmpty || !seen.add(k)) continue;
      out.add(t.trim());
      if (out.length >= 12) break;
    }
    return out;
  }

  Future<void> _loadRecent() async {
    final local = await _readLocal();
    if (mounted && local.isNotEmpty) setState(() => _recent = _merge(local, const []));
    final server = await ref.read(searchApiProvider).recentSearches();
    if (mounted) setState(() => _recent = _merge(local, server));
  }
""")

rep("""    if (t.isEmpty) return;
    _focus.unfocus();
    context.pushReplacement('/search?q=${Uri.encodeComponent(t)}');""",
"""    if (t.isEmpty) return;
    _saveLocal(t);
    _focus.unfocus();
    context.pushReplacement('/search?q=${Uri.encodeComponent(t)}');""")

rep("""    await ref.read(searchApiProvider).clearRecentSearches();
    if (mounted) setState(() => _recent = const []);""",
"""    await ref.read(searchApiProvider).clearRecentSearches();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_localKey);
    } catch (_) {}
    if (mounted) setState(() => _recent = const []);""")

p.write_text(s, encoding='utf-8')
print('OK : search_entry_screen.dart modifié')
