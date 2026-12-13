import 'package:flutter/material.dart' as m;
import 'package:flutter/material.dart' hide Text;

import 'i18n.dart';

/// Remplace `Text` de Flutter : mêmes paramètres, mais le texte (écrit en
/// français dans le code) est traduit à l'affichage selon la langue choisie.
/// Il suffit d'importer ce fichier et de masquer `Text` de material :
///   import 'package:flutter/material.dart' hide Text;
///   import 'package:groshop/core/i18n/text.dart';
class Text extends StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  })  : textSpan = null,
        translate = true;

  /// Texte affiché TEL QUEL, jamais traduit : messages du chat, avis, questions,
  /// descriptions… (contenu écrit par les utilisateurs).
  const Text.raw(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  })  : textSpan = null,
        translate = false;

  const Text.rich(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  })  : data = null,
        translate = true;

  final String? data;
  final bool translate;
  final InlineSpan? textSpan;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    // S'abonne à la langue : le texte se met à jour dès qu'elle change.
    return ValueListenableBuilder<String>(
      valueListenable: I18n.lang,
      builder: (context, lang, __) {
        // Arabe : texte écrit de droite à gauche (bon ordre des mots, chiffres,
        // ponctuation). Dans l'architecture de l'app (de gauche à droite), on
        // garde l'alignement à gauche ; dans un bloc de contenu RTL (carte
        // produit…) le texte commence à droite.
        final ar = lang == 'ar';
        final span = textSpan;
        final InlineSpan? shown = span == null ? null : _trSpan(span);
        final String str = shown != null
            ? shown.toPlainText(includeSemanticsLabels: false, includePlaceholders: false)
            : (translate ? tr(data ?? '') : (data ?? ''));
        // Texte arabe → sens RTL ; texte latin (nom de marque, référence…) → LTR,
        // pour que la ponctuation et les « … » restent au bon endroit.
        final dir = textDirection ??
            (ar ? (_arabic.hasMatch(str) ? TextDirection.rtl : TextDirection.ltr) : null);
        final align = textAlign ??
            (ar
                ? (Directionality.of(context) == TextDirection.ltr ? TextAlign.left : TextAlign.right)
                : null);
        if (shown != null) {
          return m.Text.rich(
            shown,
            style: style,
            strutStyle: strutStyle,
            textAlign: align,
            textDirection: dir,
            locale: locale,
            softWrap: softWrap,
            overflow: overflow,
            textScaler: textScaler,
            maxLines: maxLines,
            semanticsLabel: semanticsLabel == null ? null : tr(semanticsLabel!),
            textWidthBasis: textWidthBasis,
            textHeightBehavior: textHeightBehavior,
            selectionColor: selectionColor,
          );
        }
        return m.Text(
          str,
          style: style,
          strutStyle: strutStyle,
          textAlign: align,
          textDirection: dir,
          locale: locale,
          softWrap: softWrap,
          overflow: overflow,
          textScaler: textScaler,
          maxLines: maxLines,
          semanticsLabel: semanticsLabel == null ? null : tr(semanticsLabel!),
          textWidthBasis: textWidthBasis,
          textHeightBehavior: textHeightBehavior,
          selectionColor: selectionColor,
        );
      },
    );
  }
}

final _arabic = RegExp(r'[\u0600-\u06FF]');

InlineSpan _trSpan(InlineSpan s) {
  if (I18n.lang.value == 'fr') return s;
  if (s is TextSpan) {
    return TextSpan(
      text: s.text == null ? null : tr(s.text!),
      children: s.children?.map(_trSpan).toList(),
      style: s.style,
      recognizer: s.recognizer,
      mouseCursor: s.mouseCursor,
      onEnter: s.onEnter,
      onExit: s.onExit,
      semanticsLabel: s.semanticsLabel,
      locale: s.locale,
      spellOut: s.spellOut,
    );
  }
  return s;
}
