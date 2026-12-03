import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/services/notification_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../notifications/domain/notification_entry.dart';

/// The bell list: filter tabs (All, My Requests, Donations, Announcements,
/// Account & Chat) with unread counts, grouped by day, each with an icon
/// for what happened and its time. Tapping marks it read and opens it.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.notifications, this.now});

  /// For tests; defaults to the signed-in user's notifications.
  final Stream<List<NotificationEntry>>? notifications;
  final DateTime? now;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static final _db = FirebaseFirestore.instance;

  /// null = All.
  NotificationTab? _tab;

  late final String? _uid = widget.notifications != null
      ? null
      : FirebaseAuth.instance.currentUser?.uid;

  late final Stream<List<NotificationEntry>>? _stream =
      widget.notifications ??
      (_uid == null
          ? null
          : _db
                .collection('notifications')
                .where('userId', isEqualTo: _uid)
                .orderBy('timestamp', descending: true)
                .snapshots()
                .map(
                  (s) => [
                    for (final d in s.docs)
                      NotificationEntry.fromMap(d.id, d.data()),
                  ],
                ));

  /// Only isRead and readAt may change (firestore.rules).
  static Map<String, Object> get _read => {
    'isRead': true,
    'readAt': FieldValue.serverTimestamp(),
  };

  void _open(NotificationEntry e) {
    if (!e.isRead && widget.notifications == null) {
      _db.collection('notifications').doc(e.id).update(_read).catchError((
        Object error,
      ) {
        debugPrint('Could not mark notification read: $error');
      });
    }
    NotificationRouter.instance.open(e.data);
  }

  Future<void> _markAllRead(List<NotificationEntry> unread) async {
    if (unread.isEmpty || widget.notifications != null) return;
    try {
      for (var i = 0; i < unread.length; i += 400) {
        final batch = _db.batch();
        for (final e in unread.skip(i).take(400)) {
          batch.update(_db.collection('notifications').doc(e.id), _read);
        }
        await batch.commit();
      }
    } catch (error) {
      debugPrint('Could not mark notifications read: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not mark them as read.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_stream == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to view notifications.')),
      );
    }
    return StreamBuilder<List<NotificationEntry>>(
      stream: _stream,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <NotificationEntry>[];
        final shown = _tab == null
            ? all
            : [
                for (final e in all)
                  if (e.tab == _tab) e,
              ];
        final unreadShown = [
          for (final e in shown)
            if (!e.isRead) e,
        ];

        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            title: const Text(
              'Notifications',
              style: TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            backgroundColor: Colors.white,
            elevation: 0,
            iconTheme: const IconThemeData(color: Colors.black87),
            actions: [
              if (unreadShown.isNotEmpty)
                TextButton.icon(
                  onPressed: () => _markAllRead(unreadShown),
                  icon: const Icon(Icons.done_all, size: 18),
                  label: const Text('Mark all read'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryRed,
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              _Tabs(
                selected: _tab,
                unread: {
                  null: all.where((e) => !e.isRead).length,
                  for (final t in NotificationTab.values)
                    t: all.where((e) => !e.isRead && e.tab == t).length,
                },
                onSelected: (t) => setState(() => _tab = t),
              ),
              Expanded(child: _body(snapshot, shown)),
            ],
          ),
        );
      },
    );
  }

  Widget _body(
    AsyncSnapshot<List<NotificationEntry>> snapshot,
    List<NotificationEntry> shown,
  ) {
    if (snapshot.hasError) {
      debugPrint('Notifications failed: ${snapshot.error}');
      return const _Empty('Could not load notifications. Please try again.');
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    if (shown.isEmpty) {
      return _Empty(switch (_tab) {
        null => 'No notifications yet.',
        NotificationTab.requests => 'No updates on your blood requests yet.',
        NotificationTab.donations => 'No donor or donation updates yet.',
        NotificationTab.announcements => 'No announcements yet.',
        NotificationTab.accountAndChat => 'No account or chat updates yet.',
      });
    }
    final now = widget.now ?? DateTime.now();
    final sections = NotificationEntry.sections(shown, now);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final s in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              s.group.label.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: Colors.black45,
              ),
            ),
          ),
          for (final e in s.entries)
            NotificationTile(
              entry: e,
              time: NotificationEntry.timeLabel(e.time, now),
              onTap: () => _open(e),
            ),
        ],
      ],
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.selected,
    required this.unread,
    required this.onSelected,
  });

  final NotificationTab? selected;
  final Map<NotificationTab?, int> unread;
  final ValueChanged<NotificationTab?> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget chip(NotificationTab? tab, String label) {
      final isSelected = tab == selected;
      final count = unread[tab] ?? 0;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          selected: isSelected,
          onSelected: (_) => onSelected(tab),
          showCheckmark: false,
          selectedColor: const Color(0xFFFDECEC),
          backgroundColor: Colors.white,
          side: BorderSide(
            color: isSelected ? AppColors.primaryRed : Colors.black12,
          ),
          label: Text(
            count > 0 ? '$label · $count' : label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? AppColors.primaryRed : Colors.black87,
            ),
          ),
        ),
      );
    }

    return Container(
      color: Colors.white,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip(null, 'All'),
            for (final t in NotificationTab.values) chip(t, t.label),
          ],
        ),
      ),
    );
  }
}

/// One notification: icon for what happened, title, two lines of the
/// message, time and an unread dot.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.entry,
    required this.time,
    required this.onTap,
  });

  final NotificationEntry entry;
  final String time;
  final VoidCallback onTap;

  static (IconData, Color) look(NotificationKind kind) => switch (kind) {
    NotificationKind.request => (
      Icons.bloodtype_outlined,
      AppColors.primaryRed,
    ),
    NotificationKind.pickup => (
      Icons.local_hospital_outlined,
      Color(0xFFE65100),
    ),
    NotificationKind.application => (
      Icons.assignment_ind_outlined,
      Color(0xFF6A1B9A),
    ),
    NotificationKind.appointment => (Icons.event_outlined, Color(0xFF1565C0)),
    NotificationKind.donation => (
      Icons.volunteer_activism_outlined,
      Color(0xFF2E7D32),
    ),
    NotificationKind.account => (
      Icons.verified_user_outlined,
      Color(0xFF00838F),
    ),
    NotificationKind.chat => (Icons.chat_bubble_outline, Color(0xFF3949AB)),
    NotificationKind.announcement => (
      Icons.campaign_outlined,
      Color(0xFFF57C00),
    ),
    NotificationKind.other => (Icons.notifications_none, Colors.blueGrey),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = look(entry.kind);
    final unread = !entry.isRead;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: unread ? const Color(0xFFFFF7F7) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            entry.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: unread
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black45,
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: 6),
                          Container(
                            key: const Key('unread-dot'),
                            margin: const EdgeInsets.only(top: 4),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (entry.message.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.notifications_off_outlined,
          size: 56,
          color: Colors.grey,
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}
