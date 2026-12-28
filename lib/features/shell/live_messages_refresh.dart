import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/push_service.dart';
import '../../state/auth_provider.dart';
import '../../state/conversation_provider.dart';

/// Garde la liste des conversations « en direct » tant que l'app est ouverte :
///  • rafraîchit toutes les 6 s (comme le site) ;
///  • rafraîchit tout de suite quand une notification arrive ;
///  • rafraîchit quand l'app revient au premier plan ;
///  • se met en pause quand l'app est en arrière-plan (batterie).
class LiveMessagesRefresh extends ConsumerStatefulWidget {
  final Widget child;
  const LiveMessagesRefresh({super.key, required this.child});

  @override
  ConsumerState<LiveMessagesRefresh> createState() => _LiveMessagesRefreshState();
}

class _LiveMessagesRefreshState extends ConsumerState<LiveMessagesRefresh>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.ticks.addListener(_refresh);
    _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
  }

  void _refresh() {
    if (!mounted) return;
    if (ref.read(authProvider).valueOrNull?.user == null) return;
    ref.read(conversationsProvider.notifier).refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushService.instance.ticks.removeListener(_refresh);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
