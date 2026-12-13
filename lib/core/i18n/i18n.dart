import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

/// Traduction à l'exécution : les textes de l'app sont écrits en français
/// (source), et traduits via les dictionnaires `assets/i18n/{en,ar}.json`.
/// Format : {"s": {"français": "traduction"}, "t": {"modèle {}": "traduction {}"}}.
class I18n {
  I18n._();

  static const prefsKey = 'groshop_lang'; // même clé que le localStorage web
  static const supported = ['fr', 'en', 'ar'];

  /// Langue courante. Les widgets/app écoutent ce notifier pour se reconstruire.
  static final ValueNotifier<String> lang = ValueNotifier<String>('fr');

  static Map<String, String> _s = const {};
  static List<_Tpl> _t = const [];
  static Map<String, String> _w = const {};
  static final _word = RegExp(r"[A-Za-zÀ-ÿ']+");
  static final Map<String, String> _memo = {};
  static final Map<String, Map<String, dynamic>> _loaded = {};

  static bool get isRtl => lang.value == 'ar';

  /// À appeler dans main() avant runApp.
  static Future<void> init(SharedPreferences prefs) async {
    final saved = prefs.getString(prefsKey);
    final l = supported.contains(saved) ? saved! : 'fr';
    await _load(l);
    lang.value = l;
  }

  /// Change la langue, la mémorise et notifie l'app.
  static Future<void> setLang(String l, SharedPreferences prefs) async {
    if (!supported.contains(l)) return;
    await prefs.setString(prefsKey, l);
    await _load(l);
    if (lang.value == l) {
      // Même langue : rien à reconstruire.
      return;
    }
    lang.value = l;
  }

  static Future<void> _load(String l) async {
    _memo.clear();
    if (l == 'fr') {
      _s = const {};
      _t = const [];
      _w = const {};
      return;
    }
    try {
      var data = _loaded[l];
      if (data == null) {
        final raw = await rootBundle.loadString('assets/i18n/$l.json');
        data = jsonDecode(raw) as Map<String, dynamic>;
        _loaded[l] = data;
      }
      final s = <String, String>{};
      (data['s'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
        s[_norm(k)] = v as String;
      });
      final t = <_Tpl>[];
      (data['t'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
        final tpl = _Tpl.build(_norm(k), v as String);
        if (tpl != null) t.add(tpl);
      });
      // Les modèles les plus spécifiques (plus de texte fixe) d'abord.
      t.sort((a, b) => b.literalLen.compareTo(a.literalLen));
      final w = <String, String>{};
      (data['w'] as Map<String, dynamic>? ?? const {}).forEach((k, v) {
        w[_norm(k)] = v as String;
      });
      _s = s;
      _t = t;
      _w = w;
    } catch (e) {
      debugPrint('i18n: chargement de "$l" impossible : $e');
      _s = const {};
      _t = const [];
      _w = const {};
    }
  }

  static String _norm(String s) => s.replaceAll('’', "'");

  /// Traduit une chaîne française. Renvoie la chaîne telle quelle si inconnue.
  static String tr(String text) {
    if (lang.value == 'fr' || text.isEmpty) return text;
    final cached = _memo[text];
    if (cached != null) return cached;
    final out = _translate(text);
    if (_memo.length > 4000) _memo.clear();
    _memo[text] = out;
    return out;
  }

  static String _translate(String text) {
    final start = text.length - text.trimLeft().length;
    final end = text.trimRight().length;
    if (end <= start) return text;
    final lead = text.substring(0, start);
    final trail = text.substring(end);
    final core = text.substring(start, end);
    final r = _core(core, 0);
    return r == null ? text : '$lead$r$trail';
  }

  static String? _core(String core, int depth) {
    final n = _norm(core);
    final direct = _s[n];
    if (direct != null) return direct;
    for (final t in _t) {
      final m = t.re.firstMatch(n);
      if (m == null) continue;
      final groups = <String>[];
      for (var i = 1; i <= m.groupCount; i++) {
        final g = m.group(i) ?? '';
        // Une valeur capturée (nom de plan, statut…) peut elle-même être traduisible.
        String v = g;
        if (depth < 1 && g.isNotEmpty && RegExp(r'[A-Za-zÀ-ÿ]{3,}').hasMatch(g)) {
          v = _core(g.trim(), depth + 1) ?? g;
          if (v != g && g != g.trim()) v = g.replaceFirst(g.trim(), v);
        }
        groups.add(v);
      }
      return t.fill(groups);
    }
    // Dates / mois français abrégés : « 12 déc. 2026 ».
    return _months(n) ?? _words(n);
  }

  /// Dernier recours, pour les libellés composés (« 55,00 TND / pièce »,
  /// « mercredi 16 décembre ») : traduit mot à mot les mots connus (unités,
  /// jours, mois…). Seulement pour un texte court (≤ 2 mots) ou qui contient un chiffre.
  static String? _words(String s) {
    if (_w.isEmpty) return null;
    final n = _word.allMatches(s).length;
    // Jamais sur une phrase longue (description, message…) : risque de mélange.
    if (n > 6) return null;
    if (n > 2 && !RegExp(r'\d').hasMatch(s)) return null;
    var changed = false;
    final out = s.replaceAllMapped(_word, (m) {
      final t = _w[m.group(0)!];
      if (t == null) return m.group(0)!;
      changed = true;
      return t;
    });
    return changed ? out : null;
  }

  static const _monthsFr = <String, List<String>>{
    'janv.': ['Jan', 'جانفي'],
    'févr.': ['Feb', 'فيفري'],
    'mars': ['Mar', 'مارس'],
    'avr.': ['Apr', 'أفريل'],
    'mai': ['May', 'ماي'],
    'juin': ['Jun', 'جوان'],
    'juil.': ['Jul', 'جويلية'],
    'août': ['Aug', 'أوت'],
    'sept.': ['Sep', 'سبتمبر'],
    'oct.': ['Oct', 'أكتوبر'],
    'nov.': ['Nov', 'نوفمبر'],
    'déc.': ['Dec', 'ديسمبر'],
  };

  static String? _months(String s) {
    if (!RegExp(r'^\d{1,2} \S+ ?\d{0,4}$').hasMatch(s)) return null;
    final parts = s.split(' ');
    if (parts.length < 2) return null;
    final m = _monthsFr[parts[1]];
    if (m == null) return null;
    final idx = lang.value == 'ar' ? 1 : 0;
    parts[1] = m[idx];
    return parts.join(' ');
  }
}

/// Raccourci global : `tr('Texte français')`.
String tr(String text) => I18n.tr(text);

class _Tpl {
  _Tpl(this.re, this.dst, this.literalLen);
  final RegExp re;
  final String dst; // traduction avec « {} » (ou « {n} » pour réordonner)
  final int literalLen;

  static final _ph = RegExp(r'\{(\d*)\}');

  static _Tpl? build(String src, String dst) {
    final pieces = src.split('{}');
    if (pieces.length < 2) return null;
    final buf = StringBuffer('^');
    for (var i = 0; i < pieces.length; i++) {
      buf.write(RegExp.escape(pieces[i]));
      if (i < pieces.length - 1) buf.write('(.*?)');
    }
    buf.write(r'$');
    final lit = pieces.fold<int>(0, (a, b) => a + b.length);
    return _Tpl(RegExp(buf.toString(), dotAll: true), dst, lit);
  }

  String fill(List<String> groups) {
    var seq = 0;
    return dst.replaceAllMapped(_ph, (m) {
      final num = m.group(1)!;
      final i = num.isEmpty ? seq++ : int.parse(num) - 1;
      return i >= 0 && i < groups.length ? groups[i] : '';
    });
  }
}

/// Comme `tr`, pour un texte facultatif (hint, label…).
String? trn(String? text) => text == null ? null : I18n.tr(text);
