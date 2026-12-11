import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

class CatalogSearchBar extends StatefulWidget {
  const CatalogSearchBar({
    required this.controller,
    required this.onChanged,
    required this.onFilterPressed,
    super.key,
    this.onSubmitted,
    this.hasActiveFilters = false,
    this.hintText,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onFilterPressed;
  final bool hasActiveFilters;
  final String? hintText;
  final bool autofocus;

  @override
  State<CatalogSearchBar> createState() => _CatalogSearchBarState();
}

class _CatalogSearchBarState extends State<CatalogSearchBar> {
  late final FocusNode _focusNode = FocusNode()..addListener(_onFocusChanged);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(CatalogSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  void _onTextChanged() => setState(() {});
  void _onFocusChanged() => setState(() {});

  void _clearSearch() {
    widget.controller.clear();
    widget.onChanged('');
    _focusNode.requestFocus();
  }

  void _submitSearch(String value) {
    widget.onSubmitted?.call(value);
    _focusNode.unfocus();
  }

  void _escapeSearch() {
    if (widget.controller.text.isNotEmpty) {
      _clearSearch();
    } else {
      _focusNode.unfocus();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          _RoundControlButton(
            tooltip: widget.hasActiveFilters
                ? context.l10n.catFilterActive
                : context.l10n.catFilterProducts,
            onPressed: widget.onFilterPressed,
            hasIndicator: widget.hasActiveFilters,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : GearixMotion.quick,
              child: Icon(
                widget.hasActiveFilters
                    ? Icons.filter_alt_rounded
                    : Icons.tune_rounded,
                key: ValueKey(widget.hasActiveFilters),
                color: widget.hasActiveFilters
                    ? gearix.primary
                    : gearix.textSecondary,
                size: 23,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedContainer(
              duration: reduceMotion ? Duration.zero : GearixMotion.quick,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                boxShadow: _focusNode.hasFocus
                    ? [
                        BoxShadow(
                          color: gearix.glow.withValues(alpha: .14),
                          blurRadius: 14,
                        ),
                      ]
                    : const [],
              ),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape):
                      _escapeSearch,
                },
                child: TextField(
                  autofocus: widget.autofocus,
                  focusNode: _focusNode,
                  controller: widget.controller,
                  onChanged: widget.onChanged,
                  onSubmitted: _submitSearch,
                  onTapOutside: (_) => _focusNode.unfocus(),
                  textInputAction: TextInputAction.search,
                  style: TextStyle(
                    color: gearix.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.hintText ?? context.l10n.catSearchHint,
                    hintStyle: TextStyle(
                      color: gearix.textSecondary.withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 22,
                      color: gearix.primary,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    suffixIcon: SizedBox.square(
                      dimension: 44,
                      child: AnimatedSwitcher(
                        duration: GearixMotion.adaptive(
                          context,
                          GearixMotion.quick,
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.center,
                          children: [
                            for (final child in previous)
                              ExcludeSemantics(
                                child: IgnorePointer(child: child),
                              ),
                            ?current,
                          ],
                        ),
                        child: widget.controller.text.isEmpty
                            ? const SizedBox.shrink(
                                key: ValueKey('search-empty'),
                              )
                            : IconButton(
                                key: const ValueKey('search-clear'),
                                tooltip: context.l10n.catClearSearch,
                                padding: EdgeInsets.zero,
                                onPressed: _clearSearch,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: gearix.textSecondary,
                                ),
                              ),
                      ),
                    ),
                    filled: true,
                    fillColor: gearix.card,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(
                        color: isDark
                            ? gearix.border
                            : gearix.border.withValues(alpha: 0.8),
                        width: 1,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: gearix.primary, width: 1.6),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (constraints.maxWidth >= 360) ...[
            const SizedBox(width: 10),
            _RoundControlButton(
              tooltip: context.l10n.catSubmitSearch,
              onPressed: () => _submitSearch(widget.controller.text),
              child: Icon(
                Icons.arrow_forward_rounded,
                color: _focusNode.hasFocus
                    ? gearix.primary
                    : gearix.textSecondary,
                size: 22,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoundControlButton extends StatelessWidget {
  const _RoundControlButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
    this.hasIndicator = false,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;
  final bool hasIndicator;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: gearix.card,
            shape: BoxShape.circle,
            border: Border.all(
              color: hasIndicator ? gearix.primary : gearix.border,
              width: hasIndicator ? 1.4 : 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              icon: child,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            ),
          ),
        ),
        if (hasIndicator)
          PositionedDirectional(
            end: 1,
            top: 1,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: gearix.accent,
                shape: BoxShape.circle,
                border: Border.all(color: gearix.card, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
