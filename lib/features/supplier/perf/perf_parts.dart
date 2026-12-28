// Briques communes de l'espace fournisseur : couleurs, note, tendance, période, notes de l'équipe.
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:groshop/core/app_image_cache.dart';
import 'package:groshop/core/dates.dart';
import 'package:groshop/core/format.dart';
import 'package:groshop/core/gs_icons.dart';
import 'package:groshop/core/i18n/i18n.dart';
import 'package:groshop/core/i18n/text.dart';
import '../../../core/theme.dart';
import '../../../data/models/product_perf.dart';
import 'product_score.dart';

const sOrange = Color(0xFFFF8A00);
const sOrangeSoft = Color(0xFFFFF1E3);
const sInk = Color(0xFF1F2937);
const sMute = Color(0xFF6B7280);
const sFaint = Color(0xFF8B8A84);
const sLine = Color(0xFFECEAE4);
const sTile = Color(0xFFF6F5F1);
const sGreen = Color(0xFF1FB57A);
const sGreenSoft = Color(0xFFE2F8EE);
const sBlue = Color(0xFF4F7CFF);
const sBlueSoft = Color(0xFFE8EEFF);
const sViolet = Color(0xFF8B5CF6);
const sVioletSoft = Color(0xFFF0EAFF);
const sRed = Color(0xFFD92D20);
const sRedSoft = Color(0xFFFDECEA);

TextStyle sText(double size, {FontWeight w = FontWeight.w400, Color c = sInk, double? h}) =>
    AppTheme.body(size: size, weight: w, color: c).copyWith(height: h);

/// 1500 → « 1 500 », 107.25 → « 107,25 », 7 → « 7 »
String amount(num v) => v == v.roundToDouble() ? thousands(v.round()) : money(v);

String spent(num s) {
  final n = s.round();
  if (n == 0) return '–';
  return n < 60 ? '$n s' : '${n ~/ 60} min ${'${n % 60}'.padLeft(2, '0')}';
}

BoxDecoration sBox({double r = 16, Color line = sLine, Color bg = Colors.white}) =>
    BoxDecoration(color: bg, borderRadius: BorderRadius.circular(r), border: Border.all(color: line));

class SThumb extends StatelessWidget {
  final String? url;
  final double size, radius;
  final IconData empty;
  const SThumb(this.url, {super.key, this.size = 52, this.radius = 12, this.empty = GsIcons.imageOff});

  @override
  Widget build(BuildContext context) {
    final none = Icon(empty, size: size * .38, color: sFaint);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: sTile, borderRadius: BorderRadius.circular(radius)),
      child: (url ?? '').isEmpty
          ? none
          : CachedNetworkImage(
              cacheManager: AppImageCache.instance,
              imageUrl: url!,
              memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              fadeInDuration: Duration.zero,
              fadeOutDuration: Duration.zero,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => none),
    );
  }
}

/// Note sur 100 dans un anneau.
class ScoreRing extends StatelessWidget {
  final int score;
  final double size;
  const ScoreRing(this.score, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Note $score sur 100'),
        child: ExcludeSemantics(
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _Ring(score, size >= 60 ? 6 : 4),
              child: Center(
                  child: Text.raw('$score',
                      textScaler: TextScaler.noScaling,
                      style: sText(size * (score == 100 ? .29 : .34), w: FontWeight.w600))),
            ),
          ),
        ),
      );
}

class _Ring extends CustomPainter {
  final int score;
  final double w;
  _Ring(this.score, this.w);
  @override
  void paint(Canvas c, Size s) {
    final r = (s.width - w) / 2, o = s.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFEEF0F3);
    c.drawCircle(o, r, p);
    if (score > 0) {
      c.drawArc(Rect.fromCircle(center: o, radius: r), -math.pi / 2, 2 * math.pi * score / 100, false, p..color = scoreColor(score));
    }
  }

  @override
  bool shouldRepaint(_Ring o) => o.score != score;
}

/// +12 % ou −8 % par rapport à la période d'avant (rien si pas de comparaison).
class Trend extends StatelessWidget {
  final num cur, prev;
  const Trend(this.cur, this.prev, {super.key});
  @override
  Widget build(BuildContext context) {
    if (prev == 0 || cur == prev) return const SizedBox.shrink();
    final pct = ((cur - prev) / prev * 100).round(), up = pct >= 0;
    final col = up ? const Color(0xFF0E9F6E) : sRed;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? GsIcons.trendingUp : GsIcons.trendingDown, size: 12, color: col),
      const SizedBox(width: 3),
      Text.raw('\u200E${up ? '+' : '−'}${math.min(pct.abs(), 999)} %', style: sText(12, w: FontWeight.w500, c: col)),
    ]);
  }
}

class SChip extends StatelessWidget {
  final String label;
  final String? count;
  final bool on;
  final VoidCallback onTap;
  final double height;
  const SChip(this.label, {super.key, required this.on, required this.onTap, this.count, this.height = 36});
  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? sOrange : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: on ? sOrange : sLine)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(widthFactor: 1, child: Text.rich(
                  TextSpan(text: label, children: [
                    if (count != null) TextSpan(text: '  $count', style: TextStyle(color: on ? Colors.white : sMute, fontWeight: FontWeight.w600)),
                  ]),
                  maxLines: 1,
                  style: sText(13.5, w: on ? FontWeight.w600 : FontWeight.w400, c: on ? Colors.white : sInk))),
            ),
          ),
        ),
      );
}

const _periods = {
  'today': "Aujourd'hui", '7d': '7 jours', '30d': '30 jours', '90d': '3 mois', '365d': '1 an', 'all': 'Depuis le début',
};

String isoDay(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Aujourd'hui · 7 jours · … · Choisir les dates (puis Du / Au).
class PeriodPicker extends StatelessWidget {
  final PerfPeriod value;
  final ValueChanged<PerfPeriod> onChange;
  final double pad;
  const PeriodPicker({super.key, required this.value, required this.onChange, this.pad = 14});

  @override
  Widget build(BuildContext context) {
    final custom = value.period == null, now = DateTime.now();
    Widget date(String label, String v, DateTime min, DateTime max, ValueChanged<String> set) => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: sText(13.5, c: sMute)),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final d = await pickDay(context, DateTime.parse(v), min, max);
              if (d != null) set(isoDay(d));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: sBox(r: 12),
              child: Text.raw(shortDateYear(DateTime.parse(v)), style: sText(14)),
            ),
          ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Row(children: [
          for (final e in _periods.entries) ...[
            SChip(e.value, on: value.period == e.key, onTap: () => onChange(PerfPeriod(e.key))),
            const SizedBox(width: 6),
          ],
          SChip('Choisir les dates',
              on: custom, onTap: () => onChange(PerfPeriod.dates(isoDay(now.subtract(const Duration(days: 29))), isoDay(now)))),
        ]),
      ),
      if (custom)
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
          child: Wrap(spacing: 14, runSpacing: 8, children: [
            date('Du', value.from!, DateTime(2024), DateTime.parse(value.to!), (v) => onChange(PerfPeriod.dates(v, value.to))),
            date('Au', value.to!, DateTime.parse(value.from!), now, (v) => onChange(PerfPeriod.dates(value.from, v))),
          ]),
        ),
    ]);
  }
}

const _months = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
const _week = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

/// Petit calendrier dans la langue de l'app.
Future<DateTime?> pickDay(BuildContext context, DateTime at, DateTime min, DateTime max) => showModalBottomSheet<DateTime>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(child: _Calendar(at: at, min: min, max: max)),
    );

class _Calendar extends StatefulWidget {
  final DateTime at, min, max;
  const _Calendar({required this.at, required this.min, required this.max});
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _m = DateTime(widget.at.year, widget.at.month);
  @override
  Widget build(BuildContext context) {
    final lead = _m.weekday - 1, n = DateTime(_m.year, _m.month + 1, 0).day;
    final min = DateTime(widget.min.year, widget.min.month, widget.min.day);
    bool ok(DateTime d) => !d.isBefore(min) && !d.isAfter(widget.max);
    Widget nav(IconData i, String label, int step, bool on) => IconButton(
        tooltip: tr(label), onPressed: on ? () => setState(() => _m = DateTime(_m.year, _m.month + step)) : null, icon: Icon(i, size: 22));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          nav(GsIcons.chevronLeft, 'Mois précédent', -1, _m.isAfter(min)),
          Expanded(child: Text.raw('${tr(_months[_m.month - 1])} ${_m.year}', textAlign: TextAlign.center, style: sText(16, w: FontWeight.w600))),
          nav(GsIcons.chevronRight, 'Mois suivant', 1, DateTime(_m.year, _m.month + 1).isBefore(widget.max)),
        ]),
        Row(children: [for (final d in _week) Expanded(child: Text(d, textAlign: TextAlign.center, style: sText(12, c: sMute)))]),
        const SizedBox(height: 6),
        for (var w = 0; w * 7 < lead + n; w++)
          Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: Builder(builder: (_) {
                final day = w * 7 + i - lead + 1;
                if (day < 1 || day > n) return const SizedBox(height: 44);
                final d = DateTime(_m.year, _m.month, day), sel = isoDay(d) == isoDay(widget.at);
                return InkResponse(
                  onTap: ok(d) ? () => Navigator.pop(context, d) : null,
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: sel ? sOrange : null, shape: BoxShape.circle),
                    child: Text.raw('$day', style: sText(15, c: sel ? Colors.white : ok(d) ? sInk : const Color(0xFFC4C8CE))),
                  ),
                );
              })),
          ]),
      ]),
    );
  }
}

/// Un conseil : quoi faire, pourquoi, et combien de points il rapporte.
class TipRow extends StatelessWidget {
  final Tip tip;
  final String? action;
  final VoidCallback? onTap;
  final bool first;
  const TipRow(this.tip, {super.key, this.action, this.onTap, this.first = false});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: sLine))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Icon(tip.icon, size: 20, color: sOrange),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                    TextSpan(text: tip.title, children: [
                      if (tip.points > 0)
                        TextSpan(text: '  ${tr('+${tip.points} points')}', style: const TextStyle(color: Color(0xFF0E9F6E), fontWeight: FontWeight.w600)),
                    ]),
                    style: sText(14.5, w: FontWeight.w500, h: 1.35)),
                const SizedBox(height: 2),
                Text.raw(tip.why, style: sText(13.5, c: sMute, h: 1.4)),
              ]),
            ),
            if (action != null) ...[
              const SizedBox(width: 10),
              Text(action!, style: sText(13.5, w: FontWeight.w600, c: sOrange)),
            ],
          ]),
        ),
      );
}

/// « ! » orange : une note de l'équipe attend.
class NoteMark extends StatelessWidget {
  final double size;
  const NoteMark({super.key, this.size = 20});
  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Note à lire'),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: sOrange, shape: BoxShape.circle),
          child: Text.raw('!',
              textScaler: TextScaler.noScaling, style: sText(size * .68, w: FontWeight.w700, c: Colors.white, h: 1)),
        ),
      );
}

class SButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool main, busy;
  final double height;
  const SButton(this.label, {super.key, this.icon, this.onTap, this.main = false, this.busy = false, this.height = 44});
  @override
  Widget build(BuildContext context) {
    final fg = main ? Colors.white : sInk;
    return Opacity(
      opacity: busy ? .6 : 1,
      child: Material(
        color: main ? sOrange : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: main ? sOrange : sLine)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (busy)
                SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
              else if (icon != null)
                Icon(icon, size: 16, color: fg),
              if (busy || icon != null) const SizedBox(width: 8),
              Flexible(
                  child: Text(label,
                      maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: sText(14.5, w: FontWeight.w500, c: fg, h: 1.2))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Blocs gris pendant le chargement.
class SSkeleton extends StatelessWidget {
  final double height;
  final double? width;
  const SSkeleton(this.height, {super.key, this.width});
  @override
  Widget build(BuildContext context) => Container(
      height: height, width: width, decoration: BoxDecoration(color: const Color(0xFFF1F0EC), borderRadius: BorderRadius.circular(12)));
}
