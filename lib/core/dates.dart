import 'package:groshop/core/i18n/i18n.dart';

const _short = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const _long = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const _days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

/// « 31 déc. » (mois traduit)
String shortDate(DateTime d) => '${d.day} ${tr(_short[d.month - 1])}';

/// « 31 déc. 2026 »
String shortDateYear(DateTime d) => '${shortDate(d)} ${d.year}';

/// « jeudi 31 décembre »
String longDate(DateTime d) => '${tr(_days[d.weekday - 1])} ${d.day} ${tr(_long[d.month - 1])}';

/// « lun. » (jour traduit)
String shortDay(DateTime d) => tr(const ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'][d.weekday - 1]);
