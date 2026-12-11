import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';

/// Reuses a synchronous cart operation's result; feedback never gates later taps.
class CartAddFeedback extends StatefulWidget {
  const CartAddFeedback({
    super.key,
    required this.onAdd,
    required this.builder,
  });

  final bool Function() onAdd;
  final Widget Function(BuildContext context, bool added, VoidCallback submit)
  builder;

  @override
  State<CartAddFeedback> createState() => _CartAddFeedbackState();
}

class _CartAddFeedbackState extends State<CartAddFeedback> {
  bool _pressed = false;
  bool _added = false;
  Timer? _timer;

  void _submit() {
    final added = widget.onAdd();
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _added = added);
    if (added) {
      _timer = Timer(const Duration(milliseconds: 850), () {
        if (mounted) setState(() => _added = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _pressed = true),
    onPointerUp: (_) => setState(() => _pressed = false),
    onPointerCancel: (_) => setState(() => _pressed = false),
    child: AnimatedScale(
      scale: _pressed && !context.reduceMotion ? .975 : 1,
      duration: GearixMotion.adaptive(
        context,
        const Duration(milliseconds: 120),
      ),
      curve: Curves.easeOutCubic,
      child: widget.builder(context, _added, _submit),
    ),
  );
}
