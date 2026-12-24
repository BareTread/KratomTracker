import 'package:flutter/widgets.dart';

/// Builds its subtree only while it can be seen.
///
/// The tabs stay mounted behind one another so each keeps its place. Without
/// this, logging a dose on Home would also redo the Stats arithmetic and
/// re-sort the strain index in the middle of the sheet's closing slide. A
/// hidden tab (or one under a full-screen page) keeps its last build and
/// catches up in the frame it comes back.
class WhenVisible extends StatefulWidget {
  const WhenVisible({super.key, required this.builder});

  /// Listen to providers through the context given here, so their changes
  /// land on this widget and can wait.
  final WidgetBuilder builder;

  @override
  State<WhenVisible> createState() => _WhenVisibleState();
}

class _WhenVisibleState extends State<WhenVisible> {
  Widget? _last;

  @override
  Widget build(BuildContext context) {
    final visible = TickerMode.valuesOf(context).enabled;
    final last = _last;
    if (!visible && last != null) return last;
    return _last = widget.builder(context);
  }
}
