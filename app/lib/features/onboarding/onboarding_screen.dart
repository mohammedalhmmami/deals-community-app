import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:deals_community/core/design_system.dart';

/// Onboarding — 3 شرائح RTL مع انتقالات ناعمة وتصميم داكن زمردي/ذهبي.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  static const _slides = [
    _Slide(
      icon: Icons.verified_outlined,
      title: 'عروض حقيقية موثّقة',
      body:
          'كل عرض يمرّ على مجتمعك: تصويت فعّال أو منتهي، ومصداقية متجر محسوبة — فلا خصم وهمي بعد اليوم.',
    ),
    _Slide(
      icon: Icons.radar_outlined,
      title: 'رادار حيّ لحيّك وشارعك',
      body:
          'خريطة تفاعلية تعرض العروض حولك لحظة بلحظة، بالمسافة الدقيقة واسم الحي والشارع.',
    ),
    _Slide(
      icon: Icons.notifications_active_outlined,
      title: 'تنبيهات ذكية عند المرور',
      body:
          'حدّد كلمة أو متجراً أو نسبة خصم، وننبّهك فقط عند مرورك قرب عرض يهمك — بلا إزعاج.',
    ),
  ];

  void _next() {
    if (_index < _slides.length - 1) {
      _page.nextPage(
          duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
    } else {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => context.go('/'),
                  child: const Text('تخطي',
                      style: TextStyle(color: Colors.white70)),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _page,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemCount: _slides.length,
                  itemBuilder: (context, i) {
                    final s = _slides[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Hero(
                            tag: 'onboarding-icon-$i',
                            child: Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: AppColors.goldGradient,
                                boxShadow: AppShadows.glowGold,
                              ),
                              child:
                                  Icon(s.icon, size: 64, color: Colors.white),
                            ),
                          ),
                          const SizedBox(height: 40),
                          Text(
                            s.title,
                            style: const TextStyle(
                              fontFamily: AppType.displayFamily,
                              fontSize: 28,
                              fontWeight: AppType.black,
                              color: Colors.white,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.body,
                            style: const TextStyle(
                                fontSize: 16,
                                height: 1.8,
                                color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_slides.length, (i) {
                  final active = i == _index;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 28 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active ? AppColors.gold : Colors.white38,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: const Color(0xFF14201A),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: _next,
                    child: Text(
                      _index == _slides.length - 1 ? 'ابدأ الآن' : 'التالي',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: AppType.bold),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => context.go('/'),
                child: const Text('تصفح كضيف',
                    style: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _Slide {
  final IconData icon;
  final String title;
  final String body;
  const _Slide({required this.icon, required this.title, required this.body});
}
