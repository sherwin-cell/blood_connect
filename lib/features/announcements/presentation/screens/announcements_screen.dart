import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/announcement.dart';

const _blue = Color(0xFF1565C0);
const _softBlue = Color(0xFFE3F2FD);

/// PRC-Sorsogon announcements and events (Official Workflow §6.2 #10),
/// newest first. Read-only: PRC publishes them from the admin web.
class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key, this.announcements});

  /// Test hook; defaults to the published ones in Firestore.
  final Stream<List<Announcement>>? announcements;

  static Stream<List<Announcement>> _published() => FirebaseFirestore.instance
      .collection('announcements')
      .where('status', isEqualTo: 'published')
      .snapshots()
      .map(
        (s) => Announcement.published(
          s.docs.map((d) => MapEntry(d.id, d.data())),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9F9),
      appBar: AppBar(
        title: const Text(
          'Announcements',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),
      body: StreamBuilder<List<Announcement>>(
        stream: announcements ?? _published(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            debugPrint('Announcements failed: ${snapshot.error}');
            return const _Message(
              'Could not load announcements. Please try again later.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primaryRed),
            );
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const _Message('No announcements from PRC-Sorsogon yet.');
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => AnnouncementCard(items[i]),
          );
        },
      ),
    );
  }
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard(this.item, {super.key});

  final Announcement item;

  static String? eventWhen(Announcement a) {
    final date = DateTime.tryParse(a.eventDate ?? '');
    if (date == null) return null;
    final day = DateFormat('EEEE, MMMM d, y').format(date);
    final parts = (a.eventTime ?? '').split(':');
    if (parts.length != 2) return day;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return day;
    final time = DateFormat('h:mm a').format(DateTime(2000, 1, 1, h, m));
    return '$day, $time';
  }

  @override
  Widget build(BuildContext context) {
    final when = item.isEvent ? eventWhen(item) : null;
    final posted = item.publishedAt == null
        ? null
        : DateFormat('MMM d, y').format(item.publishedAt!);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Badge(item.isEvent),
              const Spacer(),
              if (posted != null)
                Text(
                  posted,
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          if (item.isEvent && (when != null || item.eventPlace != null)) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _softBlue,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (when != null)
                    _EventLine(Icons.calendar_today_outlined, when),
                  if (when != null && item.eventPlace != null)
                    const SizedBox(height: 6),
                  if (item.eventPlace != null)
                    _EventLine(Icons.place_outlined, item.eventPlace!),
                ],
              ),
            ),
          ],
          if (item.message.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              item.message,
              style: const TextStyle(fontSize: 14, color: Colors.black87),
            ),
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.isEvent);

  final bool isEvent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: isEvent
          ? _softBlue
          : AppColors.primaryRed.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      isEvent ? 'Event' : 'Announcement',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: isEvent ? _blue : AppColors.primaryRed,
      ),
    ),
  );
}

class _EventLine extends StatelessWidget {
  const _EventLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: _blue),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: const TextStyle(fontSize: 13, color: _blue)),
      ),
    ],
  );
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primaryRed.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.campaign_outlined,
              size: 36,
              color: AppColors.primaryRed,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54),
          ),
        ],
      ),
    ),
  );
}
