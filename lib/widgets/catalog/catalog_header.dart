import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../theme/app_theme.dart';

class CatalogHeader extends StatelessWidget {
  const CatalogHeader({
    required this.title,
    super.key,
    this.leading,
    this.trailing,
    this.subtitle,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final topPadding = MediaQuery.paddingOf(context).top;

    return Container(
      height: topPadding + 96,
      padding: EdgeInsets.fromLTRB(12, topPadding + 8, 12, 10),
      decoration: BoxDecoration(
        gradient: gearix.brandGradient,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.35 : 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            left: 44,
            right: 44,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      gearix.accent.withValues(alpha: .8),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.bottomStart,
            child:
                leading ??
                (Navigator.canPop(context)
                    ? IconButton(
                        tooltip: context.l10n.catBack,
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.maybePop(context),
                      )
                    : null),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Semantics(
                header: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.15,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .72),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .7,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (trailing != null)
            Align(alignment: AlignmentDirectional.bottomEnd, child: trailing),
        ],
      ),
    );
  }
}
