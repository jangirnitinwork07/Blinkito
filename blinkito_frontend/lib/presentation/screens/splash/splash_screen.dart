import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/product_provider.dart';
import '../../widgets/common_widgets.dart';

/// Animated logo + tagline on a soft purple gradient, then Home.
/// The catalogue starts loading in the background so Home opens with data.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  late final Animation<double> _logoScale =
      CurvedAnimation(parent: _c, curve: const Interval(0, 0.55, curve: Curves.elasticOut));
  late final Animation<double> _logoFade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.3));
  late final Animation<double> _textFade =
      CurvedAnimation(parent: _c, curve: const Interval(0.4, 0.8, curve: Curves.easeOut));
  late final Animation<Offset> _textSlide = Tween(begin: const Offset(0, 0.4), end: Offset.zero)
      .animate(CurvedAnimation(parent: _c, curve: const Interval(0.4, 0.8, curve: Curves.easeOut)));

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<ProductProvider>().loadHome());
    _timer = Timer(const Duration(milliseconds: 2000), () {
      if (mounted) context.go(Routes.home);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: AppColors.splashGradient),
        child: Stack(
          children: [
            Positioned(top: -80, right: -60, child: _blob(220, 0.10)),
            Positioned(bottom: -100, left: -70, child: _blob(260, 0.08)),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 30,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.bolt_rounded, size: 64, color: AppColors.primary),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FadeTransition(
                    opacity: _textFade,
                    child: SlideTransition(
                      position: _textSlide,
                      child: const Column(
                        children: [
                          BlinkitoLogo(size: 34, onDark: true),
                          SizedBox(height: 10),
                          Text(
                            AppConstants.tagline,
                            style: TextStyle(color: Colors.white, fontSize: 16, letterSpacing: 0.3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 48,
              child: FadeTransition(
                opacity: _textFade,
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white70),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
      );
}
