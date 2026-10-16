import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/app_routes.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../widgets/gearix_surface.dart';
import '../widgets/hardware_illustrations.dart';
import '../widgets/welcome_components.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, this.onCompleted});

  final Future<void> Function()? onCompleted;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  static const _messages = [
    'Welcome to Gearix! Your destination for high-end gaming hardware and next-generation computing. '
        'Discover top-tier laptops, workstations, high-speed components, and elite peripherals.',
    'Engineered for peak performance. Explore RTX gaming rigs, ultrafast processors, and workstation towers '
        'crafted for gamers, creators, and hardware enthusiasts.',
    'Build and elevate your ultimate battlestation with Gearix. Direct manufacturer warranties, '
        "fast reliable shipping, and 24/7 technical support. Let's power up your setup!",
  ];

  final _pageController = PageController();
  late final AnimationController _introController;
  int _currentPage = 0;
  bool _completing = false;

  @override
  void initState() {
    super.initState();
    _introController = AnimationController(
      vsync: this,
      duration: GearixMotion.expressive,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _introController.value = 1;
    } else if (_introController.value == 0 && !_introController.isAnimating) {
      _introController.forward();
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _selectPage(int index) {
    _pageController.animateToPage(
      index,
      duration: GearixMotion.adaptive(context, GearixMotion.standard),
      curve: Curves.easeInOut,
    );
  }

  void _next() {
    if (_completing) return;
    if (_currentPage < _messages.length - 1) {
      _selectPage(_currentPage + 1);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    if (_completing) return;
    setState(() => _completing = true);
    await widget.onCompleted?.call();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.signIn, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final textStyle = TextStyle(
      fontSize: 14.5,
      height: 1.45,
      color: gearix.textPrimary,
      fontWeight: FontWeight.w400,
    );
    final safePadding = MediaQuery.paddingOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: gearix.background,
        systemNavigationBarIconBrightness: context.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: gearix.background,
        body: FadeTransition(
          opacity: CurvedAnimation(
            parent: _introController,
            curve: GearixMotion.entrance,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final contentWidth = math.min(
                constraints.maxWidth - safePadding.horizontal,
                430.0,
              );
              final scale = (contentWidth / 351).clamp(0.85, 1.12);
              final horizontalPadding = 28.0 * scale;
              final textWidth = contentWidth - horizontalPadding * 2;
              final messageHeight = _messages
                  .map((message) {
                    final painter = TextPainter(
                      text: TextSpan(text: message, style: textStyle),
                      textDirection: TextDirection.ltr,
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout(maxWidth: textWidth);
                    final height = painter.height;
                    painter.dispose();
                    return height;
                  })
                  .reduce(math.max);

              final pageHeight =
                  (170 + 22 + 35 + 12 + 6 + 104) * scale + messageHeight + 24;
              final headerHeight = 84 * scale + safePadding.top;
              final minimumHeight =
                  headerHeight +
                  48 * scale +
                  pageHeight +
                  20 * scale +
                  30 +
                  12 * scale +
                  math.max(42, 42 * MediaQuery.textScalerOf(context).scale(1)) +
                  12 +
                  26 * scale +
                  safePadding.bottom;
              final extraSpace = math.max(
                0.0,
                constraints.maxHeight - minimumHeight,
              );

              final entrance = CurvedAnimation(
                parent: _introController,
                curve: GearixMotion.entrance,
              );
              return SingleChildScrollView(
                child: Column(
                  children: [
                    CurvedBrandHeader(height: headerHeight),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 18, top: 8),
                        child: TextButton(
                          onPressed: _completing ? null : _finish,
                          child: Text(
                            'Skip',
                            style: TextStyle(
                              color: gearix.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 12 * scale + extraSpace * 0.3),
                    SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .045),
                        end: Offset.zero,
                      ).animate(entrance),
                      child: Center(
                        child: SizedBox(
                          width: contentWidth,
                          child: AnimatedSize(
                            duration: GearixMotion.adaptive(
                              context,
                              GearixMotion.quick,
                            ),
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              height: pageHeight,
                              child: PageView.builder(
                                controller: _pageController,
                                itemCount: _messages.length,
                                onPageChanged: (page) =>
                                    setState(() => _currentPage = page),
                                itemBuilder: (context, index) => _WelcomePage(
                                  page: index,
                                  message: _messages[index],
                                  scale: scale,
                                  horizontalPadding: horizontalPadding,
                                  textStyle: textStyle,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 20 * scale + extraSpace * 0.2),
                    OnboardingPageIndicator(
                      currentPage: _currentPage,
                      pageCount: _messages.length,
                      onPageSelected: _selectPage,
                    ),
                    SizedBox(height: 14 * scale),
                    GradientActionButton(
                      label: _currentPage == _messages.length - 1
                          ? 'Get Started'
                          : 'Continue',
                      onPressed: _next,
                    ),
                    SizedBox(
                      height:
                          26 * scale + safePadding.bottom + extraSpace * 0.35,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({
    required this.page,
    required this.message,
    required this.scale,
    required this.horizontalPadding,
    required this.textStyle,
  });

  final int page;
  final String message;
  final double scale;
  final double horizontalPadding;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final icon = switch (page) {
      0 => Icons.bolt_rounded,
      1 => Icons.speed_rounded,
      _ => Icons.verified_user_outlined,
    };
    return Column(
      children: [
        GearixBrandBadge(diameter: 160 * scale, showGlow: true),
        SizedBox(height: 18 * scale),
        GearixIconTile(
          icon: icon,
          size: 34 * scale,
          iconSize: 19 * scale,
          color: gearix.accent,
          cut: 11,
          radius: 6,
        ),
        SizedBox(height: 12 * scale),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Text(
            message,
            style: textStyle,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
          ),
        ),
        SizedBox(height: 10 * scale),
        SizedBox(
          height: 104 * scale,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LaptopIllustration(width: 104 * scale, height: 104 * scale),
              SizedBox(width: 27 * scale),
              DesktopTowerIllustration(width: 100 * scale, height: 100 * scale),
            ],
          ),
        ),
      ],
    );
  }
}
