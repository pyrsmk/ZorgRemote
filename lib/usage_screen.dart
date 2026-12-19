import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'calls_view.dart';
import 'model.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final usage = ZorgScope.of(context).usage;
    final now = DateTime.now();
    final colors = Catppuccin.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const ScreenTitle(LucideIcons.gauge, 'Usage'),
        actions: const [CallsIndicator()],
      ),
      body: Column(
        children: [
          const UnreachableBanner(),
          Expanded(
            child: usage == null
                ? const _NoUsage()
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _WindowCard(
                        title: 'Current session',
                        window: usage.fiveHour,
                        now: now,
                      ),
                      const SizedBox(height: 12),
                      _WindowCard(
                        title: 'Current week',
                        window: usage.sevenDay,
                        now: now,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Updated ${_ago(usage.updatedAt, now)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: colors.overlay1),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _NoUsage extends StatelessWidget {
  const _NoUsage();

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.gauge, size: 40, color: colors.overlay0),
            const SizedBox(height: 16),
            const Text('No usage yet', style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            Text(
              'Zorg learns it from an agent at work.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.overlay1),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowCard extends StatelessWidget {
  const _WindowCard({
    required this.title,
    required this.window,
    required this.now,
  });

  final String title;
  final UsageWindow? window;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Catppuccin.of(context);
    final window = this.window;
    final current = window != null && window.resetsAt.isAfter(now);
    final used = current ? window.usedPercentage : null;
    final color = switch (used) {
      null => colors.overlay0,
      >= 90 => colors.red,
      >= 75 => colors.peach,
      _ => colors.indigo,
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.mantle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(title.toUpperCase(), style: colors.sectionStyle),
              ),
              Text(
                used == null ? '–' : '$used%',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (used ?? 0) / 100,
              minHeight: 8,
              color: color,
              backgroundColor: colors.surface0,
            ),
          ),
          const SizedBox(height: 10),
          Text(switch (window) {
            null => 'Not known yet',
            _ when !current => 'Reset ${_at(window.resetsAt, now)}',
            _ => 'Resets ${_inOrAt(window.resetsAt, now)}',
          }, style: TextStyle(fontSize: 13, color: colors.subtext0)),
        ],
      ),
    );
  }
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _clockTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

String _at(DateTime time, DateTime now) {
  final sameDay =
      time.year == now.year && time.month == now.month && time.day == now.day;
  return sameDay
      ? 'at ${_clockTime(time)}'
      : '${_weekdays[time.weekday - 1]} at ${_clockTime(time)}';
}

String _inOrAt(DateTime time, DateTime now) {
  final left = time.difference(now);
  if (left >= const Duration(hours: 24)) return _at(time, now);
  final hours = left.inHours;
  final minutes = left.inMinutes % 60;
  return hours == 0 ? 'in $minutes min' : 'in $hours h $minutes min';
}

String _ago(DateTime time, DateTime now) {
  final since = now.difference(time);
  if (since < const Duration(minutes: 1)) return 'just now';
  if (since < const Duration(hours: 1)) return '${since.inMinutes} min ago';
  if (since < const Duration(hours: 24)) return '${since.inHours} h ago';
  return _at(time, now);
}
