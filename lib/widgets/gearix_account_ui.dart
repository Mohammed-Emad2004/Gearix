import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

import '../theme/app_theme.dart';
import '../theme/gearix_shapes.dart';
import '../theme/design_tokens.dart';
import 'gearix_motion.dart';

/// Uses the existing validators, then reveals and focuses the first error.
/// Validation itself stays synchronous; scrolling only helps recover from it.
bool validateGearixForm(GlobalKey<FormState> formKey) {
  final form = formKey.currentState;
  if (form == null) return false;
  final invalidFields = form.validateGranularly();
  if (invalidFields.isEmpty) return true;
  final first = invalidFields.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!first.mounted || !first.hasError) return;
    EditableText? editor;
    void findEditor(Element element) {
      if (editor != null) return;
      if (element.widget case final EditableText input) {
        editor = input;
      } else {
        element.visitChildren(findEditor);
      }
    }

    (first.context as Element).visitChildren(findEditor);
    editor?.focusNode.requestFocus();
    Scrollable.ensureVisible(
      first.context,
      alignment: .16,
      duration: GearixMotion.adaptive(first.context, GearixMotion.feedback),
      curve: GearixMotion.entrance,
    );
  });
  return false;
}

/// Responsive, account-flow-specific primitives shared by authentication,
/// profile, support, settings, and order history screens.
class GearixContentWidth extends StatelessWidget {
  const GearixContentWidth({
    super.key,
    required this.child,
    this.maxWidth = 760,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final double maxWidth;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class GearixSectionCard extends StatelessWidget {
  const GearixSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.highlighted = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final shape = GearixCutBorder(
      radius: 14,
      cut: 16,
      side: BorderSide(
        color: highlighted
            ? colors.accent.withValues(alpha: .82)
            : colors.border,
        width: highlighted ? 1.4 : 1,
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? .18 : .055),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
          if (highlighted)
            BoxShadow(
              color: colors.accent.withValues(alpha: .09),
              blurRadius: 20,
            ),
        ],
      ),
      child: Material(
        color: colors.card,
        clipBehavior: Clip.antiAlias,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class GearixSectionLabel extends StatelessWidget {
  const GearixSectionLabel({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: colors.accent),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    color: colors.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GearixIconPanel extends StatelessWidget {
  const GearixIconPanel({
    super.key,
    required this.icon,
    this.color,
    this.size = 42,
    this.iconSize = 21,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? context.gearix.accent;
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: accent.withValues(alpha: .12),
        shape: GearixCutBorder(
          radius: size * .22,
          cut: size * .22,
          side: BorderSide(color: accent.withValues(alpha: .2)),
        ),
      ),
      child: Icon(icon, color: accent, size: iconSize),
    );
  }
}

class GearixStatusChip extends StatelessWidget {
  const GearixStatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.coreStatus(label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: ShapeDecoration(
          color: color.withValues(alpha: .12),
          shape: GearixCutBorder(
            radius: 10,
            cut: 8,
            side: BorderSide(color: color.withValues(alpha: .28)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle entrance motion that automatically becomes instantaneous when the
/// platform asks for reduced motion.
class GearixEntrance extends StatelessWidget {
  const GearixEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, .035),
  });

  final Widget child;
  final Duration delay;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    return GearixReveal(
      delay: delay,
      offset: offset,
      fractionalOffset: true,
      child: child,
    );
  }
}

class GearixResponsiveSplit extends StatelessWidget {
  const GearixResponsiveSplit({
    super.key,
    required this.primary,
    required this.secondary,
    this.breakpoint = 700,
    this.gap = 18,
    this.primaryFlex = 3,
    this.secondaryFlex = 2,
  });

  final Widget primary;
  final Widget secondary;
  final double breakpoint;
  final double gap;
  final int primaryFlex;
  final int secondaryFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primary,
              SizedBox(height: gap),
              secondary,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: primaryFlex, child: primary),
            SizedBox(width: gap),
            Expanded(flex: secondaryFlex, child: secondary),
          ],
        );
      },
    );
  }
}
