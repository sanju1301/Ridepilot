import 'dart:async';
import 'package:flutter/material.dart';

/// Ephemeral local history. No messages are sent to a server or persisted.
/// This controller is designed for integration with the existing ANCS event stream.
class RideNotification {
  RideNotification({required this.id, required this.app, required this.sender,
      required this.preview, required this.receivedAt});
  final String id;
  final String app;
  final String sender;
  final String preview;
  final DateTime receivedAt;
}

class RideNotificationStore extends ChangeNotifier {
  final List<RideNotification> _history = [];
  final List<RideNotification> _visible = [];
  final Map<String, Timer> _timers = {};
  List<RideNotification> get history => List.unmodifiable(_history);
  List<RideNotification> get visible => List.unmodifiable(_visible);
  void add(RideNotification notification) {
    _history.removeWhere((n) => n.id == notification.id);
    _history.insert(0, notification);
    if (_history.length > 100) _history.removeRange(100, _history.length);
    _visible.removeWhere((n) => n.id == notification.id);
    _visible.insert(0, notification);
    if (_visible.length > 4) _visible.removeRange(4, _visible.length);
    _timers.remove(notification.id)?.cancel();
    _timers[notification.id] = Timer(const Duration(seconds: 10), () {
      _visible.removeWhere((n) => n.id == notification.id);
      _timers.remove(notification.id);
      notifyListeners();
    });
    notifyListeners();
  }
  void dismiss(String id) {
    _timers.remove(id)?.cancel();
    _visible.removeWhere((n) => n.id == id);
    notifyListeners();
  }
  void clearHistory() {
    for (final timer in _timers.values) { timer.cancel(); }
    _timers.clear();
    _visible.clear();
    _history.clear();
    notifyListeners();
  }
  @override void dispose() {
    for (final timer in _timers.values) { timer.cancel(); }
    super.dispose();
  }
}

class NotificationHistoryPage extends StatelessWidget {
 const NotificationHistoryPage({super.key,required this.store});
 final RideNotificationStore store;
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Notifications'),actions:[TextButton(onPressed:(){store.clearHistory();},child:const Text('Clear all'))]),body:AnimatedBuilder(animation:store,builder:(context,_)=>store.history.isEmpty?const Center(child:Text('No notifications yet')):ListView.builder(itemCount:store.history.length,itemBuilder:(context,i){final n=store.history[i];return ListTile(leading:Icon(n.app=='WhatsApp'?Icons.chat:n.app=='Instagram'?Icons.camera_alt:Icons.call),title:Text('${n.app} • ${n.sender}'),subtitle:Text(n.preview.isEmpty?'Notification received':n.preview,maxLines:2,overflow:TextOverflow.ellipsis),trailing:Text('${n.receivedAt.hour.toString().padLeft(2,'0')}:${n.receivedAt.minute.toString().padLeft(2,'0')}'));})));
}
