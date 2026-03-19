// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/utils/responsive_util.dart';
import '../../widgets/shared/responsive_viewport_frame.dart';

class Enterprise3DSplashUI extends StatefulWidget {
  final String? error;
  final VoidCallback? onRetry;
  
  const Enterprise3DSplashUI({
    super.key,
    this.error,
    this.onRetry,
  });

  @override
  State<Enterprise3DSplashUI> createState() => _Enterprise3DSplashUIState();
}

class _Enterprise3DSplashUIState extends State<Enterprise3DSplashUI>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _lightSweepController;
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();

    _pulseController =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);

    _lightSweepController =
        AnimationController(vsync: this, duration: const Duration(seconds: 3))
          ..repeat();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _lightSweepController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    // Responsive scaling factor
    final base = min(size.width, size.height);
    final logoSize = ResponsiveUtil.clampDouble(base * 0.35, 140, 260);
    final titleSize = ResponsiveUtil.clampDouble(base * 0.06, 28, 56);
    final taglineSize = ResponsiveUtil.clampDouble(base * 0.032, 14, 24);
    final horizontalPadding = ResponsiveUtil.pageHorizontalPadding(
      context,
      mobile: 24,
      tablet: 32,
      desktop: 40,
      largeDesktop: 48,
    );

    return Scaffold(
      backgroundColor: const Color(0xFF0F0A09),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              /// Solid Base
              /// Gradient Base
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF9C3F16),
                      Color(0xFF7B2D0C),
                      Color(0xFF5A1C0B),
                      Color(0xFF3B0F05),
                      Color(0xFF2A0C03),
                    ],
                    stops: [0.0, 0.25, 0.55, 0.8, 1.0],
                  ),
                ),
              ),

              /// Dynamic Auras
              Positioned(
                top: -size.height * 0.2,
                left: -size.width * 0.2,
                child: _AnimatedAura(
                  size: size.width * 0.8,
                  color: const Color(0xFFF9A825).withValues(alpha: 0.08),
                  duration: const Duration(seconds: 8),
                ),
              ),
              Positioned(
                bottom: -size.height * 0.1,
                right: -size.width * 0.1,
                child: _AnimatedAura(
                  size: size.width * 0.9,
                  color: const Color(0xFF3E2723).withValues(alpha: 0.12),
                  duration: const Duration(seconds: 12),
                ),
              ),

              /// Central Nebula Glow
              Center(
                child: Container(
                  width: size.width * 0.7,
                  height: size.width * 0.7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFFFAA00).withValues(alpha: 0.15),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              /// 3D depth background
              Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 1.2,
                    colors: [
                      const Color(0xFFFFAA00).withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),

              /// Back Particle Layer
              Positioned.fill(child: ParticleLayer(depth: base * 0.03)),

              /// Center Content
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 24,
                    ),
                    child: ResponsiveViewportFrame(
                      maxWidth: 720,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                    /// 3D Logo Section
                    AnimatedBuilder(
                      animation: Listenable.merge([_pulseController, _entranceController]),
                      builder: (_, __) {
                        final pulse = 1 + (_pulseController.value * 0.05);
                        final entranceScale = Curves.elasticOut.transform(_entranceController.value);

                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.001)
                            ..rotateX(0.02)
                            ..scale(pulse * entranceScale),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                               /// Logo Container with Gradient
                               Container(
                                 width: logoSize * 1.2,
                                 height: logoSize * 1.2,
                                 decoration: const BoxDecoration(
                                   gradient: LinearGradient(
                                     begin: Alignment.topCenter,
                                     end: Alignment.bottomCenter,
                                     colors: [
                                       Color(0xFF9C3F16),
                                       Color(0xFF7B2D0C),
                                       Color(0xFF5A1C0B),
                                       Color(0xFF3B0F05),
                                       Color(0xFF2A0C03),
                                     ],
                                     stops: [0.0, 0.25, 0.55, 0.8, 1.0],
                                   ),
                                 ),
                                 child: Center(
                                   child: Image.asset(
                                     "assets/logo1.jpg",
                                     height: logoSize,
                                     fit: BoxFit.contain,
                                     errorBuilder: (context, error, stackTrace) => Icon(
                                       Icons.school,
                                       color: const Color(0xFFFFAA00),
                                       size: logoSize * 0.8,
                                     ),
                                   ),
                                 ),
                               ),

                              /// Light Sweep
                              AnimatedBuilder(
                                animation: _lightSweepController,
                                builder: (_, __) {
                                  return Positioned.fill(
                                    child: IgnorePointer(
                                      child: Opacity(
                                        opacity: 0.25,
                                        child: Transform.translate(
                                          offset: Offset(
                                            -logoSize +
                                                (_lightSweepController.value *
                                                    logoSize * 2),
                                            0,
                                          ),
                                          child: Container(
                                            width: logoSize * 0.4,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.transparent,
                                                  Colors.white.withValues(alpha: 0.6),
                                                  Colors.transparent,
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),

	                    SizedBox(height: ResponsiveUtil.clampDouble(base * 0.05, 24, 40)),

                    /// Title
	                    SizedBox(
	                      width: double.infinity,
	                      child: FittedBox(
	                        fit: BoxFit.scaleDown,
	                        child: Text(
	                          "SHIKSHA NIKETAN",
	                          textAlign: TextAlign.center,
	                          style: GoogleFonts.outfit(
	                            fontSize: titleSize,
	                            letterSpacing: 4,
	                            fontWeight: FontWeight.w900,
	                            color: Colors.white.withValues(alpha: 0.95),
	                          ),
	                        ),
	                      ),
	                    ),

	                    SizedBox(height: ResponsiveUtil.clampDouble(base * 0.02, 12, 24)),

                    /// Tagline
                    Padding(
	                      padding: EdgeInsets.symmetric(
	                        horizontal: ResponsiveUtil.clampDouble(base * 0.1, 16, 72),
	                      ),
                      child: Text(
                        "Building Foundations for a Brighter Future",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: taglineSize,
                          color: Colors.white.withValues(alpha: 0.6),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    
                    if (widget.error != null) ...[
                      const SizedBox(height: 30),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          widget.error!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            color: Colors.redAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: widget.onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Attempt Reconnect'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFAA00),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 48),
                      const SizedBox(
                        width: 140,
                        child: LinearProgressIndicator(
                          backgroundColor: Colors.white10,
                          color: Color(0xFFFFAA00),
                          minHeight: 2,
                        ),
                      ),
                    ],
	                        ],
	                      ),
	                    ),
	                  ),
	                ),
	              ),

              /// Front Particle Layer
              Positioned.fill(child: ParticleLayer(depth: base * 0.06)),
            ],
          );
        },
      ),
    );
  }
}

class ParticleLayer extends StatefulWidget {
  final double depth;
  const ParticleLayer({super.key, required this.depth});

  @override
  State<ParticleLayer> createState() => _ParticleLayerState();
}

class _ParticleLayerState extends State<ParticleLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<Offset> particles;

  @override
  void initState() {
    super.initState();

    particles = List.generate(
        25, (_) => Offset(Random().nextDouble(), Random().nextDouble()));

    _controller =
        AnimationController(vsync: this, duration: const Duration(seconds: 25))
          ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        return CustomPaint(
          painter: ParticlePainter(
              particles, _controller.value, widget.depth),
        );
      },
    );
  }
}

class ParticlePainter extends CustomPainter {
  final List<Offset> particles;
  final double progress;
  final double depth;

  ParticlePainter(this.particles, this.progress, this.depth);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFAA00).withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);

    final glowPaint = Paint()
      ..color = const Color(0xFFFFAA00).withValues(alpha: 0.08)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    for (var p in particles) {
      final dx = p.dx * size.width;
      final dy =
          (p.dy * size.height + progress * depth) % size.height;
      
      // Draw a soft outer glow
      canvas.drawCircle(Offset(dx, dy), max(3.0, depth / 8), glowPaint);
      // Draw the core particle
      canvas.drawCircle(Offset(dx, dy), max(1.0, depth / 20), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _AnimatedAura extends StatefulWidget {
  final double size;
  final Color color;
  final Duration duration;

  const _AnimatedAura({
    required this.size,
    required this.color,
    required this.duration,
  });

  @override
  State<_AnimatedAura> createState() => _AnimatedAuraState();
}

class _AnimatedAuraState extends State<_AnimatedAura>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: 1.0 + (_controller.value * 0.2),
          child: Opacity(
            opacity: 0.5 + (_controller.value * 0.5),
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    widget.color,
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
