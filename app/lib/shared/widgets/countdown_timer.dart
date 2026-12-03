import 'dart:async';
import 'package:flutter/material.dart';
import 'package:deals_community/core/design_system.dart';

/// عدّاد تنازلي حي — يتحدث كل ثانية.
class CountdownTimer extends StatefulWidget {
  final DateTime expiresAt;
  final bool compact;
  final TextStyle? textStyle;
  const CountdownTimer({
    super.key,
    required this.expiresAt,
    this.compact = false,
    this.textStyle,
  });

  @override
  State<CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<CountdownTimer> {
  Timer? _timer;
  Duration _left = Duration.zero;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final left = widget.expiresAt.difference(DateTime.now());
    if (!mounted) return;
    setState(() => _left = left.isNegative ? Duration.zero : left);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_left == Duration.zero) {
      return Text('انتهى العرض',
          style: widget.textStyle ??
              TextStyle(
                  color: AppColors.ruby,
                  fontWeight: AppType.bold,
                  fontSize: 13));
    }
    final h = _left.inHours;
    final m = _left.inMinutes % 60;
    final s = _left.inSeconds % 60;
    final label = widget.compact
        ? 'ينتهي خلال ${_two(h)}:${_two(m)}:${_two(s)}'
        : 'ينتهي خلال $h ساعة و $m دقيقة';
    return Text(
      label,
      style: widget.textStyle ??
          TextStyle(
            color: AppColors.ruby,
            fontWeight: AppType.bold,
            fontSize: 13,
          ),
    );
  }

  String _two(int v) => v.toString().padLeft(2, '0');
}
