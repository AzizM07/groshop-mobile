import 'package:groshop/core/app_image_cache.dart';
import 'dart:collection';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Télécharge à l'avance les photos (cache disque de CachedNetworkImage) pour
/// qu'elles s'affichent tout de suite, sans passer par un état « vide ».
final _seen = HashSet<String>();
final _queue = Queue<String>();
int _active = 0;

void warmImages(Iterable<String?> urls, {int max = 36}) {
  var n = 0;
  for (final u in urls) {
    if (u == null || !u.startsWith('http')) continue;
    if (n++ >= max) break;
    if (_seen.add(u)) _queue.add(u);
  }
  _pump();
}

void _pump() {
  while (_active < 6 && _queue.isNotEmpty) {
    final u = _queue.removeFirst();
    _active++;
    AppImageCache.instance
        .getSingleFile(u)
        .then<void>((_) {}, onError: (_) {})
        .whenComplete(() {
      _active--;
      _pump();
    });
  }
}
